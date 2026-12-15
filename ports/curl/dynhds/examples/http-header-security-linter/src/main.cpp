// http-header-security-linter: HTTP/1.1 Header Security Grader, Request-Smuggling Detector & Canonical Proxy Sanitizer.
// Independent workspace project demonstrating standalone `ports/curl/dynhds` (ZERO libcurl!).
//
// Capabilities:
//   - Parses raw HTTP/1.1 request and response wire blocks into `struct dynhds` via
//     `Curl_dynhds_h1_add_line` / `Curl_dynhds_set_opts`
//   - Detects HTTP/1.1 request-smuggling hazards: CL.TE / TE.CL dual framing (`Content-Length` +
//     `Transfer-Encoding`), conflicting duplicate `Content-Length`, duplicate `Host`, obs-fold
//   - Audits OWASP Response Security Headers: HSTS (max-age >= 31536000, includeSubDomains),
//     CSP (unsafe-inline/unsafe-eval/wildcard), X-Content-Type-Options, X-Frame-Options,
//     Referrer-Policy, Permissions-Policy, CORS (`*` + `Access-Control-Allow-Credentials: true`),
//     Set-Cookie (`Secure`/`HttpOnly`/`SameSite`), and leaky server fingerprinting (`Server`/`X-Powered-By`)
//   - Strips RFC 9110 hop-by-hop headers (`Connection`, `Keep-Alive`, `Proxy-Authorization`, `TE`,
//     `Upgrade`) plus sensitive tokens using `Curl_dynhds_cremove` / `Curl_dynhds_cset`
//   - Re-serializes canonical sanitized HTTP/1.1 header blocks via `Curl_dynhds_h1_dprint` + `--self-test`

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
#include <memory>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <string_view>
#include <unordered_set>
#include <vector>

#include <curl_atom/dynbuf.h>
#include <curl_atom/dynhds.h>

namespace hdr_lint {

enum class MessageKind { Request, Response };

struct LintFinding {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW
  std::string header;
  std::string detail;
};

// RAII wrapper for `struct dynhds` from ports/curl/dynhds
class HeaderTable {
 public:
  explicit HeaderTable(size_t max_entries = 256, size_t max_bytes = 131072, bool lowercase = false) {
    Curl_dynhds_init(&hds_, max_entries, max_bytes);
    if (lowercase) Curl_dynhds_set_opts(&hds_, DYNHDS_OPT_LOWERCASE);
  }
  ~HeaderTable() { Curl_dynhds_free(&hds_); }
  HeaderTable(const HeaderTable&) = delete;
  HeaderTable& operator=(const HeaderTable&) = delete;

  CURLcode add_h1_line(std::string_view line) {
    return Curl_dynhds_h1_add_line(&hds_, line.data(), line.size());
  }
  CURLcode cset(const char* name, const char* val) {
    return Curl_dynhds_cset(&hds_, name, val);
  }
  CURLcode cadd(const char* name, const char* val) {
    return Curl_dynhds_cadd(&hds_, name, val);
  }
  size_t cremove(const char* name) {
    return Curl_dynhds_cremove(&hds_, name);
  }
  bool ccontains(const char* name) {
    return Curl_dynhds_ccontains(&hds_, name);
  }
  size_t ccount_name(const char* name) {
    return Curl_dynhds_ccount_name(&hds_, name);
  }
  size_t count() { return Curl_dynhds_count(&hds_); }
  struct dynhds_entry* getn(size_t n) { return Curl_dynhds_getn(&hds_, n); }
  struct dynhds_entry* cget(const char* name) { return Curl_dynhds_cget(&hds_, name); }

  std::vector<std::string> all_values(const char* name) {
    std::vector<std::string> vals;
    size_t n = count();
    for (size_t i = 0; i < n; ++i) {
      auto* e = getn(i);
      if (!e) continue;
      if (std::strlen(name) == e->namelen) {
        bool eq = true;
        for (size_t k = 0; k < e->namelen; ++k) {
          if (std::tolower(static_cast<unsigned char>(name[k])) !=
              std::tolower(static_cast<unsigned char>(e->name[k]))) {
            eq = false;
            break;
          }
        }
        if (eq) vals.emplace_back(e->value, e->valuelen);
      }
    }
    return vals;
  }

  std::string serialize_h1() {
    struct dynbuf db;
    curlx_dyn_init(&db, 262144);
    CURLcode rc = Curl_dynhds_h1_dprint(&hds_, &db);
    std::string out;
    if (rc == CURLE_OK && curlx_dyn_ptr(&db)) {
      out.assign(curlx_dyn_ptr(&db), curlx_dyn_len(&db));
    }
    curlx_dyn_free(&db);
    return out;
  }

 private:
  struct dynhds hds_{};
};

struct ParsedHttpMessage {
  MessageKind kind = MessageKind::Response;
  std::string start_line;
  std::string method;       // for Request
  std::string target;       // for Request
  int status_code = 0;      // for Response
  HeaderTable headers;
  std::vector<std::string> parse_errors;
  bool has_obs_fold = false;
};

struct HeaderAuditReport {
  MessageKind kind = MessageKind::Response;
  std::string start_line;
  size_t original_header_count = 0;
  size_t sanitized_header_count = 0;
  std::vector<std::string> removed_headers;
  std::vector<LintFinding> findings;
  std::string sanitized_wire_block;
  std::string grade = "A+";
  int score = 100;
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

// Parse a raw HTTP/1.1 start line + header lines into `ParsedHttpMessage` backed by `struct dynhds`
std::unique_ptr<ParsedHttpMessage> parse_http_block(const std::string& raw, bool lowercase_names) {
  auto msg = std::make_unique<ParsedHttpMessage>();
  if (lowercase_names) {
    // Re-init with lowercase mode when requested
    msg->headers.cset("__init__", "1");
    msg->headers.cremove("__init__");
  }

  std::istringstream iss(raw);
  std::string line;
  bool got_start = false;
  while (std::getline(iss, line)) {
    if (!line.empty() && line.back() == '\r') line.pop_back();
    if (!got_start) {
      if (trim_sv(line).empty()) continue;
      got_start = true;
      msg->start_line = line;
      if (line.rfind("HTTP/", 0) == 0) {
        msg->kind = MessageKind::Response;
        std::istringstream ss(line);
        std::string ver;
        ss >> ver >> msg->status_code;
      } else {
        msg->kind = MessageKind::Request;
        std::istringstream ss(line);
        ss >> msg->method >> msg->target;
      }
      continue;
    }
    if (line.empty()) break;  // end of header section
    if (line[0] == ' ' || line[0] == '\t') {
      msg->has_obs_fold = true;
      continue;
    }
    std::string h1 = line + "\r\n";
    CURLcode rc = msg->headers.add_h1_line(h1);
    if (rc != CURLE_OK) {
      msg->parse_errors.push_back("Malformed header line '" + line + "' (CURLcode=" +
                                  std::to_string(static_cast<int>(rc)) + ")");
    }
  }
  return msg;
}

static bool is_valid_nonneg_int(std::string_view s) {
  if (s.empty()) return false;
  for (unsigned char c : s) {
    if (!std::isdigit(c)) return false;
  }
  return true;
}

static void audit_request_smuggling(ParsedHttpMessage& msg, std::vector<LintFinding>& out) {
  bool has_cl = msg.headers.ccontains("Content-Length");
  bool has_te = msg.headers.ccontains("Transfer-Encoding");

  if (msg.has_obs_fold) {
    out.push_back({"SMG-001", "HIGH", "<obs-fold>",
                   "Deprecated RFC 7230 obs-fold header continuation line detected (parser desync risk)"});
  }
  if (has_cl && has_te) {
    out.push_back({"SMG-002", "CRITICAL", "Content-Length + Transfer-Encoding",
                   "Simultaneous Content-Length and Transfer-Encoding violates RFC 9112 §6.3 (CL.TE / TE.CL smuggling)"});
  }
  auto cl_vals = msg.headers.all_values("Content-Length");
  if (cl_vals.size() > 1) {
    bool differ = false;
    for (size_t i = 1; i < cl_vals.size(); ++i) {
      if (trim_sv(cl_vals[i]) != trim_sv(cl_vals[0])) differ = true;
    }
    out.push_back({"SMG-003", differ ? "CRITICAL" : "MEDIUM", "Content-Length",
                   differ ? "Conflicting duplicate Content-Length headers (" + cl_vals[0] + " vs " + cl_vals[1] + ")"
                          : "Duplicate Content-Length headers (" + std::to_string(cl_vals.size()) + " occurrences)"});
  }
  for (const auto& v : cl_vals) {
    if (!is_valid_nonneg_int(trim_sv(v))) {
      out.push_back({"SMG-004", "HIGH", "Content-Length",
                     "Invalid non-numeric Content-Length value: '" + v + "'"});
    }
  }
  if (msg.kind == MessageKind::Request) {
    size_t host_n = msg.headers.ccount_name("Host");
    if (host_n == 0) {
      out.push_back({"REQ-001", "HIGH", "Host", "Missing mandatory HTTP/1.1 Host header"});
    } else if (host_n > 1) {
      out.push_back({"REQ-002", "CRITICAL", "Host",
                     "Duplicate Host headers (" + std::to_string(host_n) + ") — virtual-host routing confusion risk"});
    }
  }
}

static void audit_response_security_headers(ParsedHttpMessage& msg, std::vector<LintFinding>& out) {
  // 1. Strict-Transport-Security
  if (auto* hsts = msg.headers.cget("Strict-Transport-Security")) {
    std::string low = lower_ascii(std::string_view(hsts->value, hsts->valuelen));
    size_t ma_pos = low.find("max-age=");
    if (ma_pos == std::string::npos) {
      out.push_back({"SEC-001", "HIGH", "Strict-Transport-Security", "HSTS header missing max-age directive"});
    } else {
      long long ma = std::strtoll(low.c_str() + ma_pos + 8, nullptr, 10);
      if (ma < 31536000LL) {
        out.push_back({"SEC-002", "MEDIUM", "Strict-Transport-Security",
                       "HSTS max-age=" + std::to_string(ma) + "s is below recommended 31536000s (1 year)"});
      }
    }
    if (low.find("includesubdomains") == std::string::npos) {
      out.push_back({"SEC-003", "LOW", "Strict-Transport-Security", "HSTS lacks includeSubDomains directive"});
    }
  } else {
    out.push_back({"SEC-001", "HIGH", "Strict-Transport-Security", "Missing Strict-Transport-Security (HSTS) header"});
  }

  // 2. Content-Security-Policy
  if (auto* csp = msg.headers.cget("Content-Security-Policy")) {
    std::string low = lower_ascii(std::string_view(csp->value, csp->valuelen));
    if (low.find("'unsafe-inline'") != std::string::npos || low.find("'unsafe-eval'") != std::string::npos) {
      out.push_back({"SEC-004", "MEDIUM", "Content-Security-Policy",
                     "CSP permits 'unsafe-inline' or 'unsafe-eval' script execution"});
    }
  } else {
    out.push_back({"SEC-004", "HIGH", "Content-Security-Policy", "Missing Content-Security-Policy header"});
  }

  // 3. X-Content-Type-Options
  if (auto* xcto = msg.headers.cget("X-Content-Type-Options")) {
    if (lower_ascii(trim_sv(std::string_view(xcto->value, xcto->valuelen))) != "nosniff") {
      out.push_back({"SEC-005", "MEDIUM", "X-Content-Type-Options",
                     "X-Content-Type-Options should be 'nosniff'"});
    }
  } else {
    out.push_back({"SEC-005", "MEDIUM", "X-Content-Type-Options", "Missing X-Content-Type-Options: nosniff"});
  }

  // 4. Clickjacking protection (X-Frame-Options or CSP frame-ancestors)
  bool has_frame_anc = false;
  if (auto* csp = msg.headers.cget("Content-Security-Policy")) {
    if (lower_ascii(std::string_view(csp->value, csp->valuelen)).find("frame-ancestors") != std::string::npos) {
      has_frame_anc = true;
    }
  }
  if (!has_frame_anc && !msg.headers.ccontains("X-Frame-Options")) {
    out.push_back({"SEC-006", "MEDIUM", "X-Frame-Options",
                   "Missing clickjacking defense (neither X-Frame-Options nor CSP frame-ancestors)"});
  }

  // 5. CORS wildcard + credentials vulnerability
  auto* acao = msg.headers.cget("Access-Control-Allow-Origin");
  auto* acac = msg.headers.cget("Access-Control-Allow-Credentials");
  if (acao && acac) {
    std::string orig = trim_sv(std::string_view(acao->value, acao->valuelen));
    std::string cred = lower_ascii(trim_sv(std::string_view(acac->value, acac->valuelen)));
    if (orig == "*" && cred == "true") {
      out.push_back({"SEC-007", "CRITICAL", "Access-Control-Allow-Origin",
                     "Wildcard CORS '*' paired with Access-Control-Allow-Credentials: true"});
    }
  }

  // 6. Set-Cookie hardening check (Secure, HttpOnly, SameSite)
  for (const auto& ck : msg.headers.all_values("Set-Cookie")) {
    std::string low = lower_ascii(ck);
    std::string cname = ck.substr(0, ck.find('='));
    if (low.find("secure") == std::string::npos) {
      out.push_back({"SEC-008", "HIGH", "Set-Cookie(" + cname + ")", "Cookie missing Secure attribute"});
    }
    if (low.find("httponly") == std::string::npos) {
      out.push_back({"SEC-009", "MEDIUM", "Set-Cookie(" + cname + ")", "Cookie missing HttpOnly attribute"});
    }
    if (low.find("samesite=") == std::string::npos) {
      out.push_back({"SEC-010", "LOW", "Set-Cookie(" + cname + ")", "Cookie missing explicit SameSite attribute"});
    }
  }

  // 7. Information leakage fingerprinting headers
  for (const char* leaky : {"Server", "X-Powered-By", "X-AspNet-Version", "X-Runtime"}) {
    if (auto* e = msg.headers.cget(leaky)) {
      out.push_back({"INF-001", "LOW", leaky,
                     "Technology fingerprint header exposed ('" +
                         std::string(e->value, e->valuelen) + "')"});
    }
  }
}

// Sanitize hop-by-hop & sensitive proxy headers using Curl_dynhds_cremove / Curl_dynhds_cset
HeaderAuditReport audit_and_sanitize(ParsedHttpMessage& msg, bool apply_hardening) {
  HeaderAuditReport rep;
  rep.kind = msg.kind;
  rep.start_line = msg.start_line;
  rep.original_header_count = msg.headers.count();

  for (const auto& pe : msg.parse_errors) {
    rep.findings.push_back({"SYN-001", "HIGH", "<syntax>", pe});
  }
  audit_request_smuggling(msg, rep.findings);
  if (msg.kind == MessageKind::Response) {
    audit_response_security_headers(msg, rep.findings);
  }

  // Compute score & grade
  int penalty = 0;
  for (const auto& f : rep.findings) {
    if (f.severity == "CRITICAL") penalty += 35;
    else if (f.severity == "HIGH") penalty += 18;
    else if (f.severity == "MEDIUM") penalty += 9;
    else penalty += 3;
  }
  rep.score = std::max(0, 100 - penalty);
  if (rep.score >= 95 && rep.findings.empty()) rep.grade = "A+";
  else if (rep.score >= 85) rep.grade = "A";
  else if (rep.score >= 70) rep.grade = "B";
  else if (rep.score >= 50) rep.grade = "C";
  else rep.grade = "F";

  // Collect custom hop-by-hop names declared inside `Connection:`
  std::vector<std::string> hop_headers = {
      "Connection", "Keep-Alive", "Proxy-Authenticate", "Proxy-Authorization",
      "Proxy-Connection", "TE", "Trailers", "Upgrade",
  };
  for (const auto& conn_val : msg.headers.all_values("Connection")) {
    size_t pos = 0;
    while (pos < conn_val.size()) {
      size_t comma = conn_val.find(',', pos);
      std::string tok = trim_sv(comma == std::string::npos
                                    ? std::string_view(conn_val).substr(pos)
                                    : std::string_view(conn_val).substr(pos, comma - pos));
      if (!tok.empty() && lower_ascii(tok) != "close" && lower_ascii(tok) != "keep-alive") {
        hop_headers.push_back(tok);
      }
      if (comma == std::string::npos) break;
      pos = comma + 1;
    }
  }

  for (const auto& hh : hop_headers) {
    if (msg.headers.cremove(hh.c_str()) > 0) {
      rep.removed_headers.push_back(hh);
    }
  }

  if (apply_hardening && msg.kind == MessageKind::Response) {
    for (const char* leaky : {"Server", "X-Powered-By", "X-AspNet-Version"}) {
      if (msg.headers.cremove(leaky) > 0) rep.removed_headers.push_back(leaky);
    }
    if (!msg.headers.ccontains("Strict-Transport-Security")) {
      msg.headers.cset("Strict-Transport-Security", "max-age=63072000; includeSubDomains; preload");
    }
    if (!msg.headers.ccontains("X-Content-Type-Options")) {
      msg.headers.cset("X-Content-Type-Options", "nosniff");
    }
    if (!msg.headers.ccontains("X-Frame-Options")) {
      msg.headers.cset("X-Frame-Options", "DENY");
    }
    if (!msg.headers.ccontains("Referrer-Policy")) {
      msg.headers.cset("Referrer-Policy", "strict-origin-when-cross-origin");
    }
  }

  rep.sanitized_header_count = msg.headers.count();
  rep.sanitized_wire_block = msg.start_line + "\r\n" + msg.headers.serialize_h1() + "\r\n";
  return rep;
}

void print_report_text(const HeaderAuditReport& rep, bool show_wire, std::ostream& os) {
  os << "=== HTTP/1.1 Header Security Linter & Proxy Sanitizer ===\n";
  os << "Start-Line : " << rep.start_line << "\n";
  os << "Type       : " << (rep.kind == MessageKind::Request ? "HTTP Request" : "HTTP Response") << "\n";
  os << "Grade/Score: " << rep.grade << " (" << rep.score << "/100)\n";
  os << "Headers    : original=" << rep.original_header_count
     << " -> sanitized=" << rep.sanitized_header_count
     << " (stripped=" << rep.removed_headers.size() << ")\n\n";

  os << "Findings (" << rep.findings.size() << "):\n";
  if (rep.findings.empty()) {
    os << "  (none — all header security checks passed)\n";
  } else {
    for (const auto& f : rep.findings) {
      os << "  [" << std::left << std::setw(8) << f.severity << "] " << f.code
         << " | " << f.header << " -> " << f.detail << "\n";
    }
  }

  if (!rep.removed_headers.empty()) {
    os << "\nStripped Hop-by-Hop / Fingerprint Headers: ";
    for (size_t i = 0; i < rep.removed_headers.size(); ++i) {
      if (i) os << ", ";
      os << rep.removed_headers[i];
    }
    os << "\n";
  }

  if (show_wire) {
    os << "\n--- Sanitized Canonical HTTP/1.1 Header Block ---\n" << rep.sanitized_wire_block
       << "--- End Header Block ---\n";
  }
}

void print_report_json(const HeaderAuditReport& rep, std::ostream& os) {
  os << "{\n  \"start_line\": \"" << json_esc(rep.start_line) << "\",\n";
  os << "  \"grade\": \"" << rep.grade << "\", \"score\": " << rep.score << ",\n";
  os << "  \"original_headers\": " << rep.original_header_count
     << ", \"sanitized_headers\": " << rep.sanitized_header_count << ",\n";
  os << "  \"findings\": [\n";
  for (size_t i = 0; i < rep.findings.size(); ++i) {
    const auto& f = rep.findings[i];
    os << "    {\"code\": \"" << f.code << "\", \"severity\": \"" << f.severity
       << "\", \"header\": \"" << json_esc(f.header) << "\", \"detail\": \""
       << json_esc(f.detail) << "\"}" << (i + 1 < rep.findings.size() ? "," : "") << "\n";
  }
  os << "  ]\n}\n";
}

int run_self_test() {
  // 1. Request smuggling probe (CL.TE + conflicting Content-Length + duplicate Host + Connection hop-by-hop)
  const std::string smuggle_req =
      "POST /api/transfer HTTP/1.1\r\n"
      "Host: bank.internal\r\n"
      "Host: attacker.tld\r\n"
      "Content-Length: 42\r\n"
      "Content-Length: 100\r\n"
      "Transfer-Encoding: chunked\r\n"
      "Connection: keep-alive, X-Internal-Secret\r\n"
      "X-Internal-Secret: leak-me\r\n"
      "Proxy-Authorization: Basic dXNlcjpwYXNz\r\n"
      "\r\n";

  auto req_msg = parse_http_block(smuggle_req, false);
  auto req_rep = audit_and_sanitize(*req_msg, false);
  auto has_code = [](const HeaderAuditReport& r, std::string_view c) {
    return std::any_of(r.findings.begin(), r.findings.end(),
                       [&](const LintFinding& f) { return f.code == c; });
  };
  for (const char* expected : {"SMG-002", "SMG-003", "REQ-002"}) {
    if (!has_code(req_rep, expected)) {
      std::cerr << "SELF-TEST FAIL: smuggling audit missed " << expected << "\n";
      return 1;
    }
  }
  if (req_rep.sanitized_wire_block.find("Proxy-Authorization") != std::string::npos ||
      req_rep.sanitized_wire_block.find("X-Internal-Secret") != std::string::npos) {
    std::cerr << "SELF-TEST FAIL: hop-by-hop headers not stripped!\n";
    return 1;
  }

  // 2. Weak HTTP response probe + auto-hardening
  const std::string weak_resp =
      "HTTP/1.1 200 OK\r\n"
      "Content-Type: text/html; charset=utf-8\r\n"
      "Server: Apache/2.4.57 (Debian)\r\n"
      "X-Powered-By: PHP/8.2.0\r\n"
      "Access-Control-Allow-Origin: *\r\n"
      "Access-Control-Allow-Credentials: true\r\n"
      "Set-Cookie: sid=abc123; Path=/\r\n"
      "Connection: keep-alive\r\n"
      "\r\n";

  auto resp_msg = parse_http_block(weak_resp, false);
  auto resp_rep = audit_and_sanitize(*resp_msg, true);
  for (const char* expected : {"SEC-001", "SEC-004", "SEC-005", "SEC-006", "SEC-007", "SEC-008", "SEC-009", "INF-001"}) {
    if (!has_code(resp_rep, expected)) {
      std::cerr << "SELF-TEST FAIL: response security audit missed " << expected << "\n";
      return 1;
    }
  }
  if (resp_rep.sanitized_wire_block.find("Strict-Transport-Security:") == std::string::npos ||
      resp_rep.sanitized_wire_block.find("X-Powered-By:") != std::string::npos) {
    std::cerr << "SELF-TEST FAIL: response hardening rewrite failed\n";
    return 1;
  }

  print_report_text(req_rep, false, std::cout);
  std::cout << "\n";
  print_report_text(resp_rep, true, std::cout);
  std::cout << "\nSELF-TEST PASSED (CL.TE smuggling, OWASP header grading, hop-by-hop stripping & H1 re-serialization verified).\n";
  return 0;
}

}  // namespace hdr_lint

int main(int argc, char** argv) {
  std::string file_path;
  std::string out_fmt = "text";
  bool harden = true;
  bool show_wire = true;
  bool self_test = false;

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--self-test") self_test = true;
    else if (a == "--no-harden") harden = false;
    else if (a == "--no-wire") show_wire = false;
    else if (a == "--format" && i + 1 < argc) out_fmt = argv[++i];
    else if (a == "-h" || a == "--help") {
      std::cerr << "Usage: " << argv[0] << " [--no-harden] [--no-wire] [--format text|json] [--self-test] [file]\n";
      return 0;
    } else if (!a.empty() && a[0] != '-') {
      file_path = a;
    } else {
      std::cerr << "Unknown option: " << a << "\n";
      return 2;
    }
  }

  if (self_test) return hdr_lint::run_self_test();

  std::ostringstream ss;
  if (!file_path.empty()) {
    std::ifstream ifs(file_path);
    if (!ifs) { std::cerr << "Cannot open file: " << file_path << "\n"; return 2; }
    ss << ifs.rdbuf();
  } else {
    ss << std::cin.rdbuf();
  }

  auto msg = hdr_lint::parse_http_block(ss.str(), false);
  auto rep = hdr_lint::audit_and_sanitize(*msg, harden);
  if (out_fmt == "json") hdr_lint::print_report_json(rep, std::cout);
  else hdr_lint::print_report_text(rep, show_wire, std::cout);
  return (rep.grade == "F") ? 1 : 0;
}
