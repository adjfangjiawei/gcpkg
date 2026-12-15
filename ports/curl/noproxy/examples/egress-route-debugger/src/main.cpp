// egress-route-debugger: Enterprise Egress Proxy Routing Simulator, CIDR Policy Debugger & Compliance Tester.
// Independent workspace project demonstrating standalone `ports/curl/noproxy` (ZERO libcurl!).
//
// Capabilities:
//   - Parses NO_PROXY policies (domain suffixes, exact hosts, wildcard `*`, IPv4/IPv6 CIDR blocks)
//   - Evaluates corporate service inventories with exact rule-by-rule attribution using
//     `Curl_check_noproxy`, `Curl_cidr4_match`, and `Curl_cidr6_match`
//   - Performs Static NO_PROXY Policy Linting: detects global wildcard `*` bypass hazards,
//     redundant/shadowed domain & CIDR rules, invalid prefix lengths, missing loopback/metadata exclusions
//   - Supports declarative compliance assertions (`host expect=DIRECT|PROXY`) for CI regression gates
//   - Supports two-policy `--diff` simulation showing every service whose egress path flips (DIRECT <-> PROXY)
//   - Outputs human-readable routing trace tables or structured JSON + built-in `--self-test`

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#include <curl_atom/noproxy.h>

namespace egress {

enum class RuleKind { WildcardAll, DomainSuffix, ExactHost, Cidr4, Cidr6, Invalid };

struct NoProxyRule {
  size_t index = 0;
  std::string raw;
  RuleKind kind = RuleKind::Invalid;
  std::string target;        // normalized domain or network IP
  unsigned int prefix_bits = 0;
  std::string parse_error;
};

struct PolicyLintFinding {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW
  std::string rule_raw;
  std::string detail;
};

struct ServiceTarget {
  std::string host;
  std::string environment;   // optional label: prod/internal/partner/cloud
  std::optional<bool> expect_direct;  // true=DIRECT, false=PROXY
};

struct RouteDecision {
  ServiceTarget target;
  bool direct = false;
  std::vector<size_t> matched_rule_indices;
  std::string primary_reason;
  bool assertion_ok = true;
};

struct PolicyDiffEntry {
  std::string host;
  bool before_direct = false;
  bool after_direct = false;
  std::string before_reason;
  std::string after_reason;
};

static std::string trim_sv(std::string_view sv) {
  size_t b = 0;
  while (b < sv.size() && std::isspace(static_cast<unsigned char>(sv[b]))) ++b;
  size_t e = sv.size();
  while (e > b && std::isspace(static_cast<unsigned char>(sv[e - 1]))) --e;
  return std::string(sv.substr(b, e - b));
}

static std::string lower_ascii(std::string_view sv) {
  std::string out;
  out.reserve(sv.size());
  for (unsigned char c : sv) out.push_back(static_cast<char>(std::tolower(c)));
  return out;
}

static std::string json_esc(std::string_view sv) {
  std::string out;
  out.reserve(sv.size() + 8);
  for (unsigned char c : sv) {
    if (c == '"') out += "\\\"";
    else if (c == '\\') out += "\\\\";
    else if (c == '\n') out += "\\n";
    else if (c == '\r') out += "\\r";
    else if (c == '\t') out += "\\t";
    else out.push_back(static_cast<char>(c));
  }
  return out;
}

static bool looks_like_ipv4(std::string_view s) {
  int dots = 0;
  if (s.empty()) return false;
  for (unsigned char c : s) {
    if (c == '.') ++dots;
    else if (!std::isdigit(c)) return false;
  }
  return dots == 3;
}

static bool looks_like_ipv6(std::string_view s) {
  if (s.find(':') == std::string_view::npos) return false;
  for (unsigned char c : s) {
    if (!(std::isxdigit(c) || c == ':' || c == '.')) return false;
  }
  return true;
}

static std::string strip_brackets(std::string_view s) {
  if (s.size() >= 2 && s.front() == '[' && s.back() == ']') {
    return std::string(s.substr(1, s.size() - 2));
  }
  return std::string(s);
}

static std::string rule_kind_name(RuleKind k) {
  switch (k) {
    case RuleKind::WildcardAll: return "WILDCARD";
    case RuleKind::DomainSuffix: return "DOMAIN_SUFFIX";
    case RuleKind::ExactHost: return "HOST";
    case RuleKind::Cidr4: return "CIDR4";
    case RuleKind::Cidr6: return "CIDR6";
    case RuleKind::Invalid: return "INVALID";
  }
  return "UNKNOWN";
}

// Parse comma/space separated NO_PROXY string into structured rules
std::vector<NoProxyRule> parse_noproxy_rules(const std::string& raw_policy) {
  std::vector<NoProxyRule> rules;
  size_t pos = 0;
  size_t idx = 0;
  while (pos <= raw_policy.size()) {
    size_t sep = raw_policy.find_first_of(", ", pos);
    std::string tok = trim_sv((sep == std::string::npos)
                                  ? std::string_view(raw_policy).substr(pos)
                                  : std::string_view(raw_policy).substr(pos, sep - pos));
    if (!tok.empty()) {
      NoProxyRule r;
      r.index = ++idx;
      r.raw = tok;
      if (tok == "*") {
        r.kind = RuleKind::WildcardAll;
        r.target = "*";
      } else if (size_t slash = tok.find('/'); slash != std::string::npos) {
        std::string net = strip_brackets(tok.substr(0, slash));
        std::string bits_str = tok.substr(slash + 1);
        char* endp = nullptr;
        unsigned long bits = std::strtoul(bits_str.c_str(), &endp, 10);
        bool bits_ok = (!bits_str.empty() && endp && *endp == '\0');
        if (looks_like_ipv4(net)) {
          if (!bits_ok || bits > 32) {
            r.kind = RuleKind::Invalid;
            r.parse_error = "IPv4 CIDR prefix must be 0..32 (got '/" + bits_str + "')";
          } else {
            r.kind = RuleKind::Cidr4;
            r.target = net;
            r.prefix_bits = static_cast<unsigned int>(bits);
          }
        } else if (looks_like_ipv6(net)) {
          if (!bits_ok || bits > 128) {
            r.kind = RuleKind::Invalid;
            r.parse_error = "IPv6 CIDR prefix must be 0..128 (got '/" + bits_str + "')";
          } else {
            r.kind = RuleKind::Cidr6;
            r.target = lower_ascii(net);
            r.prefix_bits = static_cast<unsigned int>(bits);
          }
        } else {
          r.kind = RuleKind::Invalid;
          r.parse_error = "Unrecognized CIDR network address '" + net + "'";
        }
      } else {
        std::string clean = lower_ascii(strip_brackets(tok));
        if (clean.front() == '.') {
          r.kind = RuleKind::DomainSuffix;
          r.target = clean;
        } else if (looks_like_ipv4(clean)) {
          r.kind = RuleKind::Cidr4;
          r.target = clean;
          r.prefix_bits = 32;
        } else if (looks_like_ipv6(clean)) {
          r.kind = RuleKind::Cidr6;
          r.target = clean;
          r.prefix_bits = 128;
        } else {
          r.kind = RuleKind::ExactHost;
          r.target = clean;
        }
      }
      rules.push_back(std::move(r));
    }
    if (sep == std::string::npos) break;
    pos = sep + 1;
  }
  return rules;
}

// Check if rule `a` completely shadows/subsumes rule `b` using Curl_check_noproxy / Curl_cidr*_match
static bool rule_shadows(const NoProxyRule& a, const NoProxyRule& b) {
  if (a.kind == RuleKind::Invalid || b.kind == RuleKind::Invalid) return false;
  if (a.kind == RuleKind::WildcardAll) return true;
  if (a.raw == b.raw) return true;

  if (a.kind == RuleKind::Cidr4 && b.kind == RuleKind::Cidr4) {
    return a.prefix_bits <= b.prefix_bits &&
           Curl_cidr4_match(b.target.c_str(), a.target.c_str(), a.prefix_bits);
  }
  if (a.kind == RuleKind::Cidr6 && b.kind == RuleKind::Cidr6) {
    return a.prefix_bits <= b.prefix_bits &&
           Curl_cidr6_match(b.target.c_str(), a.target.c_str(), a.prefix_bits);
  }
  if ((a.kind == RuleKind::DomainSuffix || a.kind == RuleKind::ExactHost) &&
      (b.kind == RuleKind::DomainSuffix || b.kind == RuleKind::ExactHost)) {
    // Curl_check_noproxy matches domain suffix rules identically to curl runtime
    std::string probe = b.target;
    if (!probe.empty() && probe.front() == '.') probe = "sub" + probe;
    return Curl_check_noproxy(probe.c_str(), a.raw.c_str());
  }
  return false;
}

// Static policy linter for corporate NO_PROXY hygiene
std::vector<PolicyLintFinding> lint_noproxy_policy(const std::string& raw_policy,
                                                   const std::vector<NoProxyRule>& rules) {
  std::vector<PolicyLintFinding> findings;

  for (const auto& r : rules) {
    if (r.kind == RuleKind::Invalid) {
      findings.push_back({"NPX-001", "HIGH", r.raw, "Malformed NO_PROXY rule: " + r.parse_error});
    } else if (r.kind == RuleKind::WildcardAll) {
      findings.push_back({"NPX-002", "CRITICAL", r.raw,
                          "Global wildcard '*' disables egress proxy for ALL destinations"});
    }
  }

  // Redundancy & shadowing analysis (O(N^2), N is typically <= 200 rules)
  for (size_t i = 0; i < rules.size(); ++i) {
    for (size_t j = 0; j < rules.size(); ++j) {
      if (i == j) continue;
      if (rules[i].raw == rules[j].raw) {
        if (i < j) {
          findings.push_back({"NPX-003", "LOW", rules[j].raw,
                              "Duplicate rule #" + std::to_string(rules[j].index) +
                                  " repeats rule #" + std::to_string(rules[i].index)});
        }
      } else if (rule_shadows(rules[i], rules[j])) {
        findings.push_back({"NPX-004", "MEDIUM", rules[j].raw,
                            "Rule #" + std::to_string(rules[j].index) + " ('" + rules[j].raw +
                                "') is completely shadowed by broader rule #" +
                                std::to_string(rules[i].index) + " ('" + rules[i].raw + "')"});
      }
    }
  }

  // Check recommended safety exclusions (loopback + cloud metadata)
  if (!Curl_check_noproxy("localhost", raw_policy.c_str()) ||
      !Curl_check_noproxy("127.0.0.1", raw_policy.c_str())) {
    findings.push_back({"NPX-005", "MEDIUM", "<policy>",
                        "Loopback (localhost / 127.0.0.1) is NOT bypassed — local IPC traffic will hit egress proxy"});
  }
  if (!Curl_check_noproxy("::1", raw_policy.c_str())) {
    findings.push_back({"NPX-006", "LOW", "<policy>",
                        "IPv6 loopback (::1) is NOT bypassed"});
  }
  if (!Curl_check_noproxy("169.254.169.254", raw_policy.c_str())) {
    findings.push_back({"NPX-007", "LOW", "<policy>",
                        "Cloud metadata IP (169.254.169.254) is NOT in NO_PROXY (may break IAM token retrieval)"});
  }

  return findings;
}

// Evaluate one target host against full NO_PROXY AND attribute exact matching rule(s)
RouteDecision evaluate_target(const ServiceTarget& tgt,
                              const std::string& raw_policy,
                              const std::vector<NoProxyRule>& rules) {
  RouteDecision dec;
  dec.target = tgt;
  std::string clean_host = strip_brackets(tgt.host);

  // Authoritative curl runtime decision via ports/curl/noproxy
  dec.direct = Curl_check_noproxy(tgt.host.c_str(), raw_policy.c_str());

  // Fine-grained rule attribution
  for (const auto& r : rules) {
    if (r.kind == RuleKind::Invalid) continue;
    bool hit = false;
    if (r.kind == RuleKind::Cidr4 && looks_like_ipv4(clean_host)) {
      hit = Curl_cidr4_match(clean_host.c_str(), r.target.c_str(), r.prefix_bits);
    } else if (r.kind == RuleKind::Cidr6 && looks_like_ipv6(clean_host)) {
      hit = Curl_cidr6_match(clean_host.c_str(), r.target.c_str(), r.prefix_bits);
    } else {
      hit = Curl_check_noproxy(tgt.host.c_str(), r.raw.c_str());
    }
    if (hit) {
      dec.matched_rule_indices.push_back(r.index);
      if (dec.primary_reason.empty()) {
        dec.primary_reason = "matched rule #" + std::to_string(r.index) + " (" +
                             rule_kind_name(r.kind) + ": " + r.raw + ")";
      }
    }
  }

  if (dec.direct && dec.primary_reason.empty()) {
    dec.primary_reason = "matched by Curl_check_noproxy";
  } else if (!dec.direct) {
    dec.primary_reason = "no rule matched -> route via EGRESS PROXY";
  }

  if (tgt.expect_direct.has_value()) {
    dec.assertion_ok = (*tgt.expect_direct == dec.direct);
  }
  return dec;
}

// Parse inventory file lines: "<host> [env=<tag>] [expect=DIRECT|PROXY]"
std::vector<ServiceTarget> parse_inventory(std::istream& in) {
  std::vector<ServiceTarget> out;
  std::string line;
  while (std::getline(in, line)) {
    std::string t = trim_sv(line);
    if (t.empty() || t[0] == '#') continue;
    std::istringstream ls(t);
    ServiceTarget st;
    if (!(ls >> st.host)) continue;
    std::string tok;
    while (ls >> tok) {
      if (tok.rfind("env=", 0) == 0) {
        st.environment = tok.substr(4);
      } else if (tok.rfind("expect=", 0) == 0) {
        std::string v = lower_ascii(tok.substr(7));
        if (v == "direct" || v == "bypass") st.expect_direct = true;
        else if (v == "proxy") st.expect_direct = false;
      }
    }
    out.push_back(std::move(st));
  }
  return out;
}

std::vector<PolicyDiffEntry> diff_policies(const std::vector<ServiceTarget>& targets,
                                           const std::string& policy_a,
                                           const std::string& policy_b) {
  auto rules_a = parse_noproxy_rules(policy_a);
  auto rules_b = parse_noproxy_rules(policy_b);
  std::vector<PolicyDiffEntry> diffs;
  for (const auto& t : targets) {
    auto da = evaluate_target(t, policy_a, rules_a);
    auto db = evaluate_target(t, policy_b, rules_b);
    if (da.direct != db.direct) {
      diffs.push_back({t.host, da.direct, db.direct, da.primary_reason, db.primary_reason});
    }
  }
  return diffs;
}

void print_text_report(const std::string& policy,
                       const std::vector<NoProxyRule>& rules,
                       const std::vector<PolicyLintFinding>& lints,
                       const std::vector<RouteDecision>& decisions,
                       std::ostream& os) {
  os << "=== Enterprise Egress NO_PROXY Route Debugger ===\n";
  os << "Policy (" << rules.size() << " rules): " << policy << "\n\n";

  os << "Parsed Rules:\n";
  for (const auto& r : rules) {
    os << "  #" << std::left << std::setw(3) << r.index << std::setw(15) << rule_kind_name(r.kind)
       << r.raw << (r.parse_error.empty() ? "" : ("  [ERROR: " + r.parse_error + "]")) << "\n";
  }

  os << "\nStatic Policy Lint (" << lints.size() << " finding(s)):\n";
  if (lints.empty()) {
    os << "  (clean)\n";
  } else {
    for (const auto& f : lints) {
      os << "  [" << std::left << std::setw(8) << f.severity << "] " << f.code
         << " | " << f.rule_raw << " -> " << f.detail << "\n";
    }
  }

  if (!decisions.empty()) {
    size_t direct_n = 0, proxy_n = 0, fail_n = 0;
    os << "\nRouting Simulation Trace:\n";
    os << std::left << std::setw(32) << "TARGET HOST" << std::setw(9) << "ROUTE"
       << std::setw(8) << "CHECK" << "ATTRIBUTION\n";
    os << std::string(100, '-') << "\n";
    for (const auto& d : decisions) {
      if (d.direct) ++direct_n; else ++proxy_n;
      if (!d.assertion_ok) ++fail_n;
      std::string chk = d.target.expect_direct.has_value()
                            ? (d.assertion_ok ? "PASS" : "FAIL")
                            : "-";
      os << std::left << std::setw(32) << d.target.host
         << std::setw(9) << (d.direct ? "DIRECT" : "PROXY")
         << std::setw(8) << chk << d.primary_reason << "\n";
    }
    os << "\nSummary: total=" << decisions.size() << " direct=" << direct_n
       << " proxy=" << proxy_n << " assertion_failures=" << fail_n << "\n";
  }
}

void print_json_report(const std::string& policy,
                       const std::vector<PolicyLintFinding>& lints,
                       const std::vector<RouteDecision>& decisions,
                       std::ostream& os) {
  os << "{\n  \"policy\": \"" << json_esc(policy) << "\",\n  \"lint_findings\": [\n";
  for (size_t i = 0; i < lints.size(); ++i) {
    os << "    {\"code\": \"" << lints[i].code << "\", \"severity\": \"" << lints[i].severity
       << "\", \"rule\": \"" << json_esc(lints[i].rule_raw) << "\", \"detail\": \""
       << json_esc(lints[i].detail) << "\"}" << (i + 1 < lints.size() ? "," : "") << "\n";
  }
  os << "  ],\n  \"decisions\": [\n";
  for (size_t i = 0; i < decisions.size(); ++i) {
    const auto& d = decisions[i];
    os << "    {\"host\": \"" << json_esc(d.target.host) << "\", \"route\": \""
       << (d.direct ? "DIRECT" : "PROXY") << "\", \"assertion_ok\": "
       << (d.assertion_ok ? "true" : "false") << ", \"reason\": \""
       << json_esc(d.primary_reason) << "\"}" << (i + 1 < decisions.size() ? "," : "") << "\n";
  }
  os << "  ]\n}\n";
}

int run_self_test() {
  const std::string policy_v1 =
      "localhost,127.0.0.0/8,::1,10.0.0.0/8,10.24.0.0/16,.corp.internal,"
      "api.corp.internal,fd00::/8,169.254.169.254,192.168.1.1/99";
  const std::string inventory_text = R"(
# Enterprise egress compliance matrix
localhost                 env=local    expect=DIRECT
127.0.0.42                env=local    expect=DIRECT
::1                       env=local    expect=DIRECT
10.24.8.15                env=prod     expect=DIRECT
10.99.1.2                 env=prod     expect=DIRECT
172.16.4.9                env=dmz      expect=PROXY
db.corp.internal          env=prod     expect=DIRECT
api.corp.internal         env=prod     expect=DIRECT
fake-corp.internal        env=public   expect=PROXY
[fd12:3456:789a::1]       env=ipv6     expect=DIRECT
[2001:db8::1]             env=public   expect=PROXY
169.254.169.254           env=cloud    expect=DIRECT
github.com                env=public   expect=PROXY
)";

  auto rules = parse_noproxy_rules(policy_v1);
  auto lints = lint_noproxy_policy(policy_v1, rules);
  std::istringstream iss(inventory_text);
  auto targets = parse_inventory(iss);

  std::vector<RouteDecision> decisions;
  for (const auto& t : targets) {
    decisions.push_back(evaluate_target(t, policy_v1, rules));
  }

  for (const auto& d : decisions) {
    if (!d.assertion_ok) {
      std::cerr << "SELF-TEST FAIL: routing assertion failed for " << d.target.host
                << " (got " << (d.direct ? "DIRECT" : "PROXY") << ")\n";
      return 1;
    }
  }

  auto has_lint = [&](std::string_view code) {
    return std::any_of(lints.begin(), lints.end(),
                       [&](const PolicyLintFinding& f) { return f.code == code; });
  };
  if (!has_lint("NPX-001") || !has_lint("NPX-004")) {
    std::cerr << "SELF-TEST FAIL: expected NPX-001 (bad /99 CIDR) and NPX-004 (shadowed rules)\n";
    return 1;
  }

  // Test policy diff simulation (adding 172.16.0.0/12 flips 172.16.4.9 from PROXY -> DIRECT)
  const std::string policy_v2 = policy_v1 + ",172.16.0.0/12";
  auto diffs = diff_policies(targets, policy_v1, policy_v2);
  if (diffs.size() != 1 || diffs[0].host != "172.16.4.9" || !diffs[0].after_direct) {
    std::cerr << "SELF-TEST FAIL: policy diff expected exactly 1 flip on 172.16.4.9\n";
    return 1;
  }

  print_text_report(policy_v1, rules, lints, decisions, std::cout);
  std::cout << "\nPolicy Diff (v1 -> v2): " << diffs.size() << " host flip(s): "
            << diffs[0].host << " PROXY -> DIRECT (" << diffs[0].after_reason << ")\n";
  std::cout << "\nSELF-TEST PASSED (13/13 IPv4/IPv6 CIDR & domain routing assertions, shadowing lint & policy diff verified).\n";
  return 0;
}

static void print_usage(const char* prog) {
  std::cerr << "Usage: " << prog << " [options]\n"
            << "  --policy <NO_PROXY>    NO_PROXY string (defaults to $NO_PROXY env)\n"
            << "  --diff <NO_PROXY_B>    Compare --policy against candidate policy B\n"
            << "  --inventory <file>     Host inventory + compliance assertions file\n"
            << "  --host <hostname>      Evaluate a single host (repeatable)\n"
            << "  --format <text|json>   Output format\n"
            << "  --self-test            Run built-in verification suite\n";
}

}  // namespace egress

int main(int argc, char** argv) {
  std::string policy;
  if (const char* env_np = std::getenv("NO_PROXY")) policy = env_np;
  else if (const char* env_np2 = std::getenv("no_proxy")) policy = env_np2;

  std::string diff_policy;
  std::string inv_file;
  std::string out_fmt = "text";
  std::vector<egress::ServiceTarget> targets;
  bool self_test = false;

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--self-test") {
      self_test = true;
    } else if (a == "--policy" && i + 1 < argc) {
      policy = argv[++i];
    } else if (a == "--diff" && i + 1 < argc) {
      diff_policy = argv[++i];
    } else if (a == "--inventory" && i + 1 < argc) {
      inv_file = argv[++i];
    } else if (a == "--host" && i + 1 < argc) {
      targets.push_back({argv[++i], "", std::nullopt});
    } else if (a == "--format" && i + 1 < argc) {
      out_fmt = argv[++i];
    } else if (a == "-h" || a == "--help") {
      egress::print_usage(argv[0]);
      return 0;
    } else {
      std::cerr << "Unknown argument: " << a << "\n";
      return 2;
    }
  }

  if (self_test) return egress::run_self_test();

  if (!inv_file.empty()) {
    std::ifstream ifs(inv_file);
    if (!ifs) {
      std::cerr << "Cannot open inventory file: " << inv_file << "\n";
      return 2;
    }
    auto loaded = egress::parse_inventory(ifs);
    targets.insert(targets.end(), loaded.begin(), loaded.end());
  }

  if (!diff_policy.empty()) {
    auto diffs = egress::diff_policies(targets, policy, diff_policy);
    std::cout << "Policy diff flips: " << diffs.size() << "\n";
    for (const auto& d : diffs) {
      std::cout << "  " << d.host << ": " << (d.before_direct ? "DIRECT" : "PROXY")
                << " -> " << (d.after_direct ? "DIRECT" : "PROXY")
                << " (" << d.after_reason << ")\n";
    }
    return 0;
  }

  auto rules = egress::parse_noproxy_rules(policy);
  auto lints = egress::lint_noproxy_policy(policy, rules);
  std::vector<egress::RouteDecision> decisions;
  bool any_fail = false;
  for (const auto& t : targets) {
    auto d = egress::evaluate_target(t, policy, rules);
    if (!d.assertion_ok) any_fail = true;
    decisions.push_back(std::move(d));
  }

  if (out_fmt == "json") egress::print_json_report(policy, lints, decisions, std::cout);
  else egress::print_text_report(policy, rules, lints, decisions, std::cout);
  return any_fail ? 1 : 0;
}
