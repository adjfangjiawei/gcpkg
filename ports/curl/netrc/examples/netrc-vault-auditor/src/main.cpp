// netrc-vault-auditor: .netrc Credential Vault Auditor, Rotation Diff & Secret-Manager Migration Exporter.
// Independent workspace project demonstrating standalone `ports/curl/netrc` + `ports/curl/crypto-sha256`,
// reusing `ports/cli11--cliutils` (CLI::App), `ports/nlohmann-json--nlohmann`, and `ports/fmt--fmtlib/format`.
// ZERO libcurl, ZERO hand-rolled CLI loops, ZERO hand-rolled JSON escaping!

#include <algorithm>
#include <array>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#include <CLI/CLI.hpp>
#include <absl/strings/ascii.h>
#include <absl/strings/escaping.h>
#include <absl/strings/match.h>
#include <absl/strings/str_join.h>
#include <fmt/core.h>
#include <fmt/format.h>
#include <nlohmann/json.hpp>
#include <re2/re2.h>
#include <zxcvbn.h>

#include <curl_atom/netrc.h>
#include <curl_atom/sha256.h>

namespace netrc_audit {

namespace fs = std::filesystem;
using json = nlohmann::json;

struct Finding {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW | INFO
  std::string subject;
  int line = 0;
  std::string detail;
};

struct RawEntry {
  int start_line = 0;
  bool is_default = false;
  std::string machine;
  std::string login;
  std::string password;
  std::string account;
  std::vector<std::string> macdefs;
  bool has_login = false;
  bool has_password = false;
};

struct ResolvedHostCheck {
  std::string host;
  std::string query_login;
  NETRCcode code = NETRC_NO_MATCH;
  std::string status_text;
  std::string resolved_login;
  std::string password_fingerprint;  // first 16 hex chars of salted SHA-256
  size_t password_len = 0;
  double entropy_bits = 0.0;
  std::string token_class;
  bool shadowed_mismatch = false;
};

struct AuditReport {
  std::string file_path;
  std::string perm_octal;
  bool perm_secure = true;
  std::vector<RawEntry> entries;
  std::vector<ResolvedHostCheck> resolved;
  std::vector<Finding> findings;
  int score = 100;
  char grade = 'A';
};

struct RotationDiffItem {
  std::string host;
  std::string change;  // ADDED | REMOVED | ROTATED | LOGIN_CHANGED | UNCHANGED | WEAKENED
  std::string old_login;
  std::string new_login;
  std::string old_fp;
  std::string new_fp;
  double old_entropy = 0.0;
  double new_entropy = 0.0;
};

static std::string redact_secret(std::string_view s) {
  if (s.empty()) return "<empty>";
  if (s.size() <= 4) return std::string(s.size(), '*');
  return fmt::format("{}{}{}", s.substr(0, 2),
                     std::string(std::min<size_t>(s.size() - 4, 8), '*'),
                     s.substr(s.size() - 2));
}

// Salted FIPS 180-4 SHA-256 secret fingerprint via `ports/curl/crypto-sha256` + `absl::BytesToHexString`
static std::string fingerprint_secret(std::string_view secret,
                                      std::string_view domain_salt = "netrc-vault-v1:") {
  std::string payload = fmt::format("{}{}", domain_salt, secret);
  unsigned char digest[32]{};
  Curl_sha256it(digest, reinterpret_cast<const unsigned char*>(payload.data()), payload.size());
  return absl::BytesToHexString(std::string_view(reinterpret_cast<const char*>(digest), 8));
}

// Real password strength & dictionary/keyboard-pattern entropy via `ports/zxcvbn-c--tsyrogitis`
static double evaluate_password_entropy(const std::string& pw,
                                        const std::string& host,
                                        const std::string& login) {
  const char* user_dict[] = {host.c_str(), login.c_str(), nullptr};
  return ZxcvbnMatch(pw.c_str(), user_dict, nullptr);
}

// Secret-token signature classification via `ports/re2--google` (linear-time regex)
static std::string classify_token_signature(std::string_view pw) {
  struct SigRule { const char* label; const char* pattern; };
  static const SigRule kRules[] = {
      {"GitHub-Token",   R"(^(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9_]{20,}|^github_pat_[A-Za-z0-9_]{20,})"},
      {"GitLab-PAT",     R"(^glpat-[A-Za-z0-9_-]{16,})"},
      {"AWS-AccessKey",  R"(^AKIA[0-9A-Z]{16}$)"},
      {"Stripe-LiveKey", R"(^(sk|rk)_live_[A-Za-z0-9]{16,})"},
      {"Slack-Token",    R"(^xox[baprs]-[A-Za-z0-9-]{12,})"},
      {"NPM-Token",      R"(^npm_[A-Za-z0-9]{20,})"},
      {"PyPI-Token",     R"(^pypi-[A-Za-z0-9_-]{20,})"},
      {"JWT-Bearer",     R"(^eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$)"},
  };
  for (const auto& rule : kRules) {
    if (RE2::PartialMatch(re2::StringPiece(pw.data(), pw.size()), rule.pattern)) {
      return rule.label;
    }
  }
  return "Password/Generic";
}

// ---------------------------------------------------------------------------
// Structural .netrc tokenizer (tracks line numbers, quotes, comments & macdef)
// ---------------------------------------------------------------------------
struct NetrcToken {
  std::string text;
  int line = 0;
  bool quoted = false;
};

static std::vector<NetrcToken> tokenize_netrc_file(const fs::path& path, std::vector<Finding>& findings) {
  std::vector<NetrcToken> toks;
  std::ifstream ifs(path);
  if (!ifs) {
    findings.push_back({"FILE-001", "CRITICAL", path.string(), 0,
                        "Unable to open .netrc file for structural scan"});
    return toks;
  }
  std::string line;
  int lineno = 0;
  bool in_macdef = false;
  while (std::getline(ifs, line)) {
    ++lineno;
    if (!line.empty() && line.back() == '\r') line.pop_back();
    if (in_macdef) {
      if (line.empty()) in_macdef = false;
      continue;
    }
    size_t i = 0;
    while (i < line.size()) {
      while (i < line.size() && std::isspace(static_cast<unsigned char>(line[i]))) ++i;
      if (i >= line.size() || line[i] == '#') break;
      NetrcToken tok;
      tok.line = lineno;
      if (line[i] == '"') {
        tok.quoted = true;
        ++i;
        bool closed = false;
        while (i < line.size()) {
          if (line[i] == '\\' && i + 1 < line.size()) {
            tok.text.push_back(line[i + 1]);
            i += 2;
          } else if (line[i] == '"') {
            closed = true;
            ++i;
            break;
          } else {
            tok.text.push_back(line[i++]);
          }
        }
        if (!closed) {
          findings.push_back({"SYN-001", "HIGH", path.filename().string(), lineno,
                              "Unterminated double-quoted token in .netrc"});
        }
      } else {
        while (i < line.size() && !std::isspace(static_cast<unsigned char>(line[i]))) {
          tok.text.push_back(line[i++]);
        }
      }
      if (!tok.text.empty() || tok.quoted) {
        if (!tok.quoted && tok.text == "macdef") {
          toks.push_back(tok);
          while (i < line.size() && std::isspace(static_cast<unsigned char>(line[i]))) ++i;
          std::string mname;
          while (i < line.size() && !std::isspace(static_cast<unsigned char>(line[i]))) {
            mname.push_back(line[i++]);
          }
          if (!mname.empty()) toks.push_back({mname, lineno, false});
          in_macdef = true;
          break;
        }
        toks.push_back(std::move(tok));
      }
    }
  }
  return toks;
}

static std::vector<RawEntry> parse_structural_entries(const std::vector<NetrcToken>& toks,
                                                      std::vector<Finding>& findings) {
  std::vector<RawEntry> entries;
  RawEntry* cur = nullptr;

  for (size_t i = 0; i < toks.size(); ++i) {
    const auto& t = toks[i];
    if (!t.quoted && t.text == "machine") {
      entries.emplace_back();
      cur = &entries.back();
      cur->start_line = t.line;
      if (i + 1 < toks.size()) {
        cur->machine = toks[++i].text;
      } else {
        findings.push_back({"SYN-002", "HIGH", "machine", t.line,
                            "'machine' directive missing hostname argument"});
      }
    } else if (!t.quoted && t.text == "default") {
      entries.emplace_back();
      cur = &entries.back();
      cur->start_line = t.line;
      cur->is_default = true;
      cur->machine = "<default>";
    } else if (!t.quoted && (t.text == "login" || t.text == "password" || t.text == "account" || t.text == "macdef")) {
      if (!cur) {
        findings.push_back({"SYN-003", "MEDIUM", t.text, t.line,
                            fmt::format("Orphan '{}' directive before any 'machine' or 'default' block", t.text)});
        if (i + 1 < toks.size()) ++i;
        continue;
      }
      if (i + 1 >= toks.size()) {
        findings.push_back({"SYN-004", "HIGH", cur->machine, t.line,
                            fmt::format("'{}' directive missing value", t.text)});
        continue;
      }
      const std::string& val = toks[++i].text;
      if (t.text == "login") {
        if (cur->has_login) {
          findings.push_back({"SYN-005", "LOW", cur->machine, t.line, "Duplicate 'login' within same machine block"});
        }
        cur->login = val;
        cur->has_login = true;
      } else if (t.text == "password") {
        if (cur->has_password) {
          findings.push_back({"SYN-006", "LOW", cur->machine, t.line, "Duplicate 'password' within same machine block"});
        }
        cur->password = val;
        cur->has_password = true;
      } else if (t.text == "account") {
        cur->account = val;
      } else if (t.text == "macdef") {
        cur->macdefs.push_back(val);
      }
    } else {
      findings.push_back({"SYN-007", "MEDIUM", t.text, t.line,
                          fmt::format("Unexpected bare token '{}' outside directive context", t.text)});
    }
  }
  return entries;
}

// ---------------------------------------------------------------------------
// Authoritative curl netrc lookup via `ports/curl/netrc`
// ---------------------------------------------------------------------------
class NetrcStoreGuard {
 public:
  NetrcStoreGuard() { Curl_netrc_init(&store_); }
  ~NetrcStoreGuard() { Curl_netrc_cleanup(&store_); }
  NetrcStoreGuard(const NetrcStoreGuard&) = delete;
  NetrcStoreGuard& operator=(const NetrcStoreGuard&) = delete;

  struct store_netrc* get() { return &store_; }

 private:
  struct store_netrc store_{};
};

static ResolvedHostCheck resolve_with_curl_netrc(NetrcStoreGuard& guard,
                                                 const std::string& file_path,
                                                 const std::string& host,
                                                 const std::string& filter_login = "") {
  ResolvedHostCheck res;
  res.host = host;
  res.query_login = filter_login;

  char* loginp = nullptr;
  char* passp = nullptr;
  if (!filter_login.empty()) {
    loginp = static_cast<char*>(std::malloc(filter_login.size() + 1));
    if (loginp) std::memcpy(loginp, filter_login.c_str(), filter_login.size() + 1);
  }
  std::string path_copy = file_path;
  res.code = Curl_parsenetrc(guard.get(), host.c_str(), &loginp, &passp, path_copy.data());
  const char* msg = Curl_netrc_strerror(res.code);
  res.status_text = msg ? msg : "unknown";

  if (loginp) {
    res.resolved_login = loginp;
    std::free(loginp);
  }
  if (passp) {
    std::string pw(passp);
    std::free(passp);
    res.password_len = pw.size();
    res.password_fingerprint = fingerprint_secret(pw);
    res.entropy_bits = evaluate_password_entropy(pw, host, res.resolved_login);
    res.token_class = classify_token_signature(pw);
  }
  return res;
}

// ---------------------------------------------------------------------------
// Complete Vault Audit Engine
// ---------------------------------------------------------------------------
AuditReport audit_netrc_file(const fs::path& path, const std::vector<std::string>& extra_probe_hosts) {
  AuditReport rep;
  rep.file_path = path.string();

  std::error_code ec;
  auto sym_st = fs::symlink_status(path, ec);
  if (ec || !fs::exists(sym_st)) {
    rep.perm_secure = false;
    rep.findings.push_back({"FILE-001", "CRITICAL", path.string(), 0, "Target .netrc file does not exist"});
    rep.score = 0;
    rep.grade = 'F';
    return rep;
  }
  if (fs::is_symlink(sym_st)) {
    rep.findings.push_back({"PERM-003", "MEDIUM", path.string(), 0,
                            ".netrc is a symlink — verify target permissions and avoid shared mounts"});
  }
  auto st = fs::status(path, ec);
  if (!ec) {
    fs::perms p = st.permissions();
    rep.perm_octal = fmt::format("{:04o}", static_cast<unsigned>(p & fs::perms::mask));
    bool group_any = (p & fs::perms::group_all) != fs::perms::none;
    bool other_any = (p & fs::perms::others_all) != fs::perms::none;
    if (other_any) {
      rep.perm_secure = false;
      rep.findings.push_back({"PERM-001", "CRITICAL", path.string(), 0,
                              fmt::format("World-accessible permissions ({}) — run `chmod 0600` immediately", rep.perm_octal)});
    } else if (group_any) {
      rep.perm_secure = false;
      rep.findings.push_back({"PERM-002", "HIGH", path.string(), 0,
                              fmt::format("Group-accessible permissions ({}) — tighten to 0600", rep.perm_octal)});
    }
  }

  auto toks = tokenize_netrc_file(path, rep.findings);
  rep.entries = parse_structural_entries(toks, rep.findings);

  std::unordered_map<std::string, int> first_machine_line;
  std::unordered_map<std::string, std::vector<std::string>> fp_to_hosts;
  int default_count = 0;
  std::vector<std::string> probe_hosts;
  std::unordered_set<std::string> seen_probes;

  for (const auto& e : rep.entries) {
    if (e.is_default) {
      ++default_count;
      if (default_count > 1) {
        rep.findings.push_back({"DUP-002", "HIGH", "<default>", e.start_line,
                                "Multiple 'default' blocks — later fallback is unreachable"});
      }
      rep.findings.push_back({"POL-001", "MEDIUM", "<default>", e.start_line,
                              "Wildcard 'default' fallback transmits credentials to ANY unmatched host"});
    } else {
      std::string low = absl::AsciiStrToLower(e.machine);
      if (auto it = first_machine_line.find(low); it != first_machine_line.end()) {
        rep.findings.push_back({"DUP-001", "HIGH", e.machine, e.start_line,
                                fmt::format("Duplicate 'machine {}' (first at line {}) — shadowing risk",
                                            e.machine, it->second)});
      } else {
        first_machine_line[low] = e.start_line;
      }
      if (seen_probes.insert(e.machine).second) probe_hosts.push_back(e.machine);
      if (!absl::StrContains(low, "localhost") && !absl::StrContains(low, ".")) {
        rep.findings.push_back({"POL-002", "LOW", e.machine, e.start_line,
                                fmt::format("Unqualified hostname '{}' — prefer FQDN to avoid DNS search-domain spoofing",
                                            e.machine)});
      }
    }

    if (!e.has_login || e.login.empty()) {
      rep.findings.push_back({"CRED-001", "MEDIUM", e.machine, e.start_line, "Entry missing 'login' username"});
    }
    if (!e.has_password || e.password.empty()) {
      rep.findings.push_back({"CRED-002", "HIGH", e.machine, e.start_line, "Entry missing or empty 'password'"});
    } else {
      double bits = evaluate_password_entropy(e.password, e.machine, e.login);
      std::string tcls = classify_token_signature(e.password);
      if (bits < 20.0) {
        rep.findings.push_back({"SEC-001", "CRITICAL", e.machine, e.start_line,
                                fmt::format("Critically weak/dictionary credential ({}, zxcvbn={:.1f} bits)",
                                            redact_secret(e.password), bits)});
      } else if (bits < 40.0) {
        rep.findings.push_back({"SEC-002", "HIGH", e.machine, e.start_line,
                                fmt::format("Low-entropy credential (len={}, zxcvbn={:.1f} bits)",
                                            e.password.size(), bits)});
      }
      if (tcls != "Password/Generic") {
        rep.findings.push_back({"TOK-001", "INFO", e.machine, e.start_line,
                                fmt::format("Static {} stored in plaintext .netrc — migrate to OIDC/keychain", tcls)});
      }
      fp_to_hosts[fingerprint_secret(e.password)].push_back(e.machine);
    }
  }

  // Cross-host secret reuse detection via SHA-256 fingerprints
  for (const auto& [fp, hosts] : fp_to_hosts) {
    if (hosts.size() > 1) {
      std::string joined = fmt::format("{}", fmt::join(hosts, ", "));
      rep.findings.push_back({"REUSE-001", "HIGH", joined, 0,
                              fmt::format("Identical secret (sha256:{}) reused across {} hosts — blast-radius hazard",
                                          fp, hosts.size())});
    }
  }

  for (const auto& h : extra_probe_hosts) {
    if (seen_probes.insert(h).second) probe_hosts.push_back(h);
  }

  NetrcStoreGuard guard;
  for (const auto& host : probe_hosts) {
    auto r = resolve_with_curl_netrc(guard, path.string(), host);
    const RawEntry* last_decl = nullptr;
    for (const auto& e : rep.entries) {
      if (!e.is_default && absl::EqualsIgnoreCase(e.machine, host)) last_decl = &e;
    }
    if (r.code == NETRC_SYNTAX_ERROR) {
      rep.findings.push_back({"CURL-001", "CRITICAL", host, 0,
                              fmt::format("Curl_parsenetrc reported syntax error: {}", r.status_text)});
    } else if (last_decl && r.code == NETRC_OK && last_decl->has_login && r.resolved_login != last_decl->login) {
      r.shadowed_mismatch = true;
      rep.findings.push_back({"SHAD-001", "HIGH", host, last_decl->start_line,
                              fmt::format("Curl_parsenetrc resolves login '{}' instead of shadowed entry '{}'",
                                          r.resolved_login, last_decl->login)});
    } else if (!last_decl && r.code == NETRC_OK && default_count > 0) {
      rep.findings.push_back({"POL-003", "MEDIUM", host, 0,
                              fmt::format("Unlisted host '{}' inherits 'default' credentials (login={})",
                                          host, r.resolved_login)});
    }
    rep.resolved.push_back(std::move(r));
  }

  int score = 100;
  for (const auto& f : rep.findings) {
    if (f.severity == "CRITICAL") score -= 30;
    else if (f.severity == "HIGH") score -= 15;
    else if (f.severity == "MEDIUM") score -= 7;
    else if (f.severity == "LOW") score -= 3;
  }
  rep.score = std::max(0, score);
  rep.grade = rep.score >= 90 ? 'A' : rep.score >= 80 ? 'B' : rep.score >= 65 ? 'C' : rep.score >= 50 ? 'D' : 'F';
  return rep;
}

// ---------------------------------------------------------------------------
// Credential Rotation Diff across two .netrc snapshots (via Curl_parsenetrc!)
// ---------------------------------------------------------------------------
std::vector<RotationDiffItem> diff_netrc_snapshots(const fs::path& before_path, const fs::path& after_path) {
  auto before = audit_netrc_file(before_path, {});
  auto after = audit_netrc_file(after_path, {});
  std::map<std::string, ResolvedHostCheck> bmap, amap;
  std::set<std::string> all_hosts;
  for (const auto& r : before.resolved) { bmap[r.host] = r; all_hosts.insert(r.host); }
  for (const auto& r : after.resolved) { amap[r.host] = r; all_hosts.insert(r.host); }

  std::vector<RotationDiffItem> items;
  for (const auto& h : all_hosts) {
    RotationDiffItem d;
    d.host = h;
    bool in_b = bmap.count(h) && bmap[h].code == NETRC_OK;
    bool in_a = amap.count(h) && amap[h].code == NETRC_OK;
    if (!in_b && in_a) {
      d.change = "ADDED";
      d.new_login = amap[h].resolved_login;
      d.new_fp = amap[h].password_fingerprint;
      d.new_entropy = amap[h].entropy_bits;
    } else if (in_b && !in_a) {
      d.change = "REMOVED";
      d.old_login = bmap[h].resolved_login;
      d.old_fp = bmap[h].password_fingerprint;
      d.old_entropy = bmap[h].entropy_bits;
    } else if (in_b && in_a) {
      d.old_login = bmap[h].resolved_login;
      d.new_login = amap[h].resolved_login;
      d.old_fp = bmap[h].password_fingerprint;
      d.new_fp = amap[h].password_fingerprint;
      d.old_entropy = bmap[h].entropy_bits;
      d.new_entropy = amap[h].entropy_bits;
      if (d.old_fp != d.new_fp) {
        d.change = (d.new_entropy + 8.0 < d.old_entropy) ? "WEAKENED" : "ROTATED";
      } else if (d.old_login != d.new_login) {
        d.change = "LOGIN_CHANGED";
      } else {
        d.change = "UNCHANGED";
      }
    }
    items.push_back(std::move(d));
  }
  return items;
}

// ---------------------------------------------------------------------------
// Secret-Manager Migration Exporter (1Password / HashiCorp Vault / .env)
// ---------------------------------------------------------------------------
static std::string sanitize_env_key(std::string_view host) {
  std::string out;
  for (unsigned char c : host) {
    out.push_back(std::isalnum(c) ? static_cast<char>(std::toupper(c)) : '_');
  }
  return out;
}

std::string export_migration_template(const AuditReport& rep, const std::string& target) {
  std::string out;
  if (target == "1password") {
    out += "# 1Password CLI (`op inject`) migration template generated by netrc-vault-auditor\n";
    for (const auto& e : rep.entries) {
      std::string slug = e.is_default ? "default" : e.machine;
      out += e.is_default ? "default\n" : fmt::format("machine {}\n", e.machine);
      out += fmt::format("  login {}\n  password op://Engineering/{}/password\n\n",
                         e.has_login ? e.login : "REPLACE_USER", slug);
    }
  } else if (target == "vault") {
    out += "# HashiCorp Vault KV v2 migration commands (secrets intentionally redacted)\n";
    for (const auto& e : rep.entries) {
      std::string slug = e.is_default ? "default" : e.machine;
      out += fmt::format("vault kv put secret/netrc/{} login=\"{}\" password=\"<ROTATE_SECRET>\"\n",
                         slug, e.has_login ? e.login : "");
    }
  } else {
    out += fmt::format("# .env.template generated from {} (zero plaintext secrets)\n", rep.file_path);
    for (const auto& e : rep.entries) {
      if (e.is_default) continue;
      std::string k = sanitize_env_key(e.machine);
      out += fmt::format("NETRC_{}_USER={}\nNETRC_{}_TOKEN=<SET_IN_SECRET_MANAGER>\n", k, e.login, k);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// Reporting via `{fmt}` & `nlohmann::json` (ZERO hand-rolled JSON or setw!)
// ---------------------------------------------------------------------------
void render_text_report(const AuditReport& rep) {
  fmt::print("=== .netrc Credential Vault Audit ===\n"
             "File        : {} (mode={}, perm_ok={})\n"
             "Entries     : {} structural block(s), {} host probe(s)\n"
             "Grade/Score : {} ({}/100)\n\n",
             rep.file_path, rep.perm_octal.empty() ? "unknown" : rep.perm_octal,
             rep.perm_secure ? "yes" : "NO", rep.entries.size(), rep.resolved.size(),
             rep.grade, rep.score);

  if (!rep.resolved.empty()) {
    fmt::print("{:<26}{:<12}{:<16}{:<18}{:<9}{}\n{}\n",
               "HOST", "STATUS", "LOGIN", "SHA256_FP", "BITS", "CLASS", std::string(94, '-'));
    for (const auto& r : rep.resolved) {
      const char* st = r.code == NETRC_OK ? "MATCH" : (r.code == NETRC_NO_MATCH ? "NO_MATCH" : "ERROR");
      fmt::print("{:<26}{:<12}{:<16}{:<18}{:<9.1f}{}\n",
                 r.host.substr(0, 25), st,
                 r.resolved_login.empty() ? "-" : r.resolved_login.substr(0, 15),
                 r.password_fingerprint.empty() ? "-" : r.password_fingerprint,
                 r.entropy_bits, r.token_class.empty() ? "-" : r.token_class);
    }
    fmt::print("\n");
  }

  fmt::print("Findings ({}):\n", rep.findings.size());
  for (const auto& f : rep.findings) {
    std::string loc = f.line > 0 ? fmt::format("{}:{}", f.subject, f.line) : f.subject;
    fmt::print("  [{:<8}] {} | {} -> {}\n", f.severity, f.code, loc, f.detail);
  }
}

json report_to_json(const AuditReport& rep) {
  json resolved = json::array();
  for (const auto& r : rep.resolved) {
    resolved.push_back({
        {"host", r.host},
        {"matched", r.code == NETRC_OK},
        {"status", r.status_text},
        {"login", r.resolved_login},
        {"sha256_fp", r.password_fingerprint},
        {"entropy_bits", std::round(r.entropy_bits * 10.0) / 10.0},
        {"token_class", r.token_class},
        {"shadowed_mismatch", r.shadowed_mismatch},
    });
  }
  json findings = json::array();
  for (const auto& f : rep.findings) {
    findings.push_back({
        {"code", f.code},
        {"severity", f.severity},
        {"subject", f.subject},
        {"line", f.line},
        {"detail", f.detail},
    });
  }
  return json{
      {"file", rep.file_path},
      {"mode", rep.perm_octal},
      {"perm_secure", rep.perm_secure},
      {"score", rep.score},
      {"grade", std::string(1, rep.grade)},
      {"resolved", std::move(resolved)},
      {"findings", std::move(findings)},
  };
}

// ---------------------------------------------------------------------------
// Self-Test (creates & removes local fixtures inside current working dir)
// ---------------------------------------------------------------------------
int run_self_test() {
  const fs::path f1 = fs::current_path() / "_netrc_selftest_v1.netrc";
  const fs::path f2 = fs::current_path() / "_netrc_selftest_v2.netrc";
  struct Cleanup {
    fs::path a, b;
    ~Cleanup() { std::error_code ec; fs::remove(a, ec); fs::remove(b, ec); }
  } guard{f1, f2};

  {
    std::ofstream ofs(f1);
    ofs << "# Corporate .netrc v1 with intentional hazards\n"
        << "machine api.github.com\n"
        << "  login ci-bot\n"
        << "  password ghp_9X7aK2mPqR8vL4nW6yZ1bC5dE0fH3jU8sT2\n\n"
        << "machine artifacts.internal.corp\n"
        << "  login deploy\n"
        << "  password admin\n\n"
        << "machine gitlab.internal.corp\n"
        << "  login ci-bot\n"
        << "  password ghp_9X7aK2mPqR8vL4nW6yZ1bC5dE0fH3jU8sT2\n\n"
        << "machine api.github.com\n"
        << "  login shadowed-user\n"
        << "  password \"Strong!Uniq#Pass987654\"\n\n"
        << "default\n"
        << "  login fallback-anon\n"
        << "  password FallbackOnly#2025!XY\n";
  }
  {
    std::ofstream ofs(f2);
    ofs << "# Rotated .netrc v2\n"
        << "machine api.github.com\n"
        << "  login ci-bot\n"
        << "  password ghp_ROTATED_k9M2pQ4rT7vW1xZ3bN5cV8mL0jH6gF\n\n"
        << "machine artifacts.internal.corp\n"
        << "  login deploy\n"
        << "  password admin\n\n"
        << "machine registry.cloud.example\n"
        << "  login publisher\n"
        << "  password npm_7H3kL9mN2pQ5rS8tV1wX4yZ6aB0cD\n";
  }

  AuditReport rep = audit_netrc_file(f1, {"unknown.external.example"});
  render_text_report(rep);

  auto has_code = [&](std::string_view code) {
    return std::any_of(rep.findings.begin(), rep.findings.end(),
                       [&](const Finding& f) { return f.code == code; });
  };
  for (const char* req : {"DUP-001", "SHAD-001", "SEC-001", "REUSE-001", "TOK-001", "POL-001", "POL-003"}) {
    if (!has_code(req)) {
      fmt::print(stderr, "FAIL: missing expected finding {}\n", req);
      return 1;
    }
  }

  // Verify JSON serialization via nlohmann::json
  auto j = report_to_json(rep);
  if (j["findings"].size() != rep.findings.size() || j["resolved"].empty()) {
    fmt::print(stderr, "FAIL: nlohmann::json report structure mismatch\n");
    return 1;
  }

  // Verify login-filtered Curl_parsenetrc lookup
  NetrcStoreGuard nguard;
  auto specific = resolve_with_curl_netrc(nguard, f1.string(), "api.github.com", "shadowed-user");
  if (specific.code != NETRC_OK || specific.resolved_login != "shadowed-user") {
    fmt::print(stderr, "FAIL: login-filtered Curl_parsenetrc did not resolve shadowed-user\n");
    return 1;
  }

  // Verify rotation diff engine
  auto diffs = diff_netrc_snapshots(f1, f2);
  bool saw_rotated = false, saw_added = false, saw_removed = false;
  for (const auto& d : diffs) {
    if (d.host == "api.github.com" && d.change == "ROTATED") saw_rotated = true;
    if (d.host == "registry.cloud.example" && d.change == "ADDED") saw_added = true;
    if (d.host == "gitlab.internal.corp" && d.change == "REMOVED") saw_removed = true;
  }
  if (!saw_rotated || !saw_added || !saw_removed) {
    fmt::print(stderr, "FAIL: rotation diff missed ROTATED/ADDED/REMOVED transitions\n");
    return 1;
  }

  // Verify migration export omits raw secrets
  std::string op_tpl = export_migration_template(rep, "1password");
  if (op_tpl.find("ghp_9X7aK2mPqR") != std::string::npos ||
      op_tpl.find("op://Engineering/api.github.com/password") == std::string::npos) {
    fmt::print(stderr, "FAIL: 1password template leaked plaintext secret\n");
    return 1;
  }

  fmt::print("\nSELF-TEST PASSED (Curl_parsenetrc lookup, SHA-256 reuse/rotation diff, nlohmann::json & migration export verified).\n");
  return 0;
}

}  // namespace netrc_audit

int main(int argc, char** argv) {
  CLI::App app{".netrc Credential Vault Auditor, Rotation Diff & Secret-Manager Migration Exporter"};
  app.require_subcommand(0, 1);

  bool self_test_flag = false;
  app.add_flag("--self-test", self_test_flag, "Run built-in verification suite");

  // Subcommand: audit
  auto* audit_cmd = app.add_subcommand("audit", "Audit a .netrc file for permissions, shadowing & weak/reused secrets");
  std::string audit_file;
  std::vector<std::string> probe_hosts;
  bool json_out = false;
  audit_cmd->add_option("file", audit_file, "Path to .netrc file")->required();
  audit_cmd->add_option("--probe,-p", probe_hosts, "Additional hostname to probe via Curl_parsenetrc");
  audit_cmd->add_flag("--json,-j", json_out, "Emit structured JSON report");

  // Subcommand: lookup
  auto* lookup_cmd = app.add_subcommand("lookup", "Run authoritative Curl_parsenetrc resolution for a host");
  std::string lookup_file, lookup_host, lookup_login;
  lookup_cmd->add_option("file", lookup_file, "Path to .netrc file")->required();
  lookup_cmd->add_option("host", lookup_host, "Target hostname")->required();
  lookup_cmd->add_option("--login,-l", lookup_login, "Optional login filter");

  // Subcommand: diff
  auto* diff_cmd = app.add_subcommand("diff", "Compare credential rotation drift between two .netrc snapshots");
  std::string diff_before, diff_after;
  bool diff_json = false;
  diff_cmd->add_option("before", diff_before, "Baseline .netrc snapshot")->required();
  diff_cmd->add_option("after", diff_after, "New .netrc snapshot")->required();
  diff_cmd->add_flag("--json,-j", diff_json, "Emit JSON diff");

  // Subcommand: export
  auto* export_cmd = app.add_subcommand("export", "Generate redacted secret-manager migration template");
  std::string export_file, export_target = "1password";
  export_cmd->add_option("file", export_file, "Path to .netrc file")->required();
  export_cmd->add_option("--target,-t", export_target, "Target format (1password|vault|dotenv)")
      ->check(CLI::IsMember({"1password", "vault", "dotenv"}));

  auto* selftest_cmd = app.add_subcommand("selftest", "Run built-in verification suite");

  CLI11_PARSE(app, argc, argv);

  if (self_test_flag || selftest_cmd->parsed()) {
    return netrc_audit::run_self_test();
  }
  if (lookup_cmd->parsed()) {
    netrc_audit::NetrcStoreGuard g;
    auto r = netrc_audit::resolve_with_curl_netrc(g, lookup_file, lookup_host, lookup_login);
    fmt::print("Host   : {}\nStatus : {}\nLogin  : {}\nSHA256 : {}\nClass  : {}\n",
               r.host, r.status_text,
               r.resolved_login.empty() ? "<none>" : r.resolved_login,
               r.password_fingerprint.empty() ? "<none>" : r.password_fingerprint,
               r.token_class.empty() ? "<none>" : r.token_class);
    return r.code == NETRC_OK ? 0 : 1;
  }
  if (diff_cmd->parsed()) {
    auto diffs = netrc_audit::diff_netrc_snapshots(diff_before, diff_after);
    if (diff_json) {
      nlohmann::json arr = nlohmann::json::array();
      for (const auto& d : diffs) {
        arr.push_back({{"host", d.host}, {"change", d.change},
                       {"old_fp", d.old_fp}, {"new_fp", d.new_fp},
                       {"old_login", d.old_login}, {"new_login", d.new_login}});
      }
      fmt::print("{}\n", arr.dump(2));
    } else {
      fmt::print("{:<28}{:<15}{:<18}{}\n{}\n", "HOST", "CHANGE", "OLD_FP", "NEW_FP", std::string(78, '-'));
      for (const auto& d : diffs) {
        fmt::print("{:<28}{:<15}{:<18}{}\n", d.host, d.change,
                   d.old_fp.empty() ? "-" : d.old_fp, d.new_fp.empty() ? "-" : d.new_fp);
      }
    }
    return 0;
  }
  if (export_cmd->parsed()) {
    auto rep = netrc_audit::audit_netrc_file(export_file, {});
    fmt::print("{}", netrc_audit::export_migration_template(rep, export_target));
    return 0;
  }
  if (audit_cmd->parsed()) {
    auto rep = netrc_audit::audit_netrc_file(audit_file, probe_hosts);
    if (json_out) fmt::print("{}\n", netrc_audit::report_to_json(rep).dump(2));
    else netrc_audit::render_text_report(rep);
    return rep.score < 50 ? 1 : 0;
  }

  fmt::print("{}", app.help());
  return 0;
}
