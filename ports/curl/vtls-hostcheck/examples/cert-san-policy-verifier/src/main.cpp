// cert-san-policy-verifier: X.509 SAN Wildcard Policy Verifier, Multi-Tenant Domain Matrix & Spoofing Auditor.
// Independent workspace project demonstrating standalone `ports/curl/vtls-hostcheck` (`Curl_cert_hostcheck`, ZERO libcurl!),
// composing `ports/cli11--cliutils`, `ports/nlohmann-json--nlohmann`, `ports/fmt--fmtlib/format`,
// `ports/yaml-cpp--jbeder`, and `ports/tabulate--p-ranav` (ZERO hand-rolled CLI/JSON/YAML/table wheels!).

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#include <CLI/CLI.hpp>
#include <absl/strings/ascii.h>
#include <absl/strings/str_join.h>
#include <absl/strings/str_split.h>
#include <fmt/core.h>
#include <fmt/format.h>
#include <libpsl.h>
#include <nlohmann/json.hpp>
#include <tabulate/table.hpp>
#include <yaml-cpp/yaml.h>

#include <curl_atom/hostcheck.h>
#include <curl_atom/inet_addr.h>

#ifndef _WIN32
#include <sys/socket.h>
#else
#include <winsock2.h>
#endif

namespace san_policy {

using json = nlohmann::json;

struct CertInventoryEntry {
  std::string cert_id;
  std::string owner_tenant;
  std::string issuer;
  int days_to_expiry = 90;
  std::vector<std::string> san_dns;
  std::vector<std::string> allowed_tenants;
};

struct ServiceEndpoint {
  std::string service_id;
  std::string tenant;
  std::string fqdn;
  std::string environment;  // prod | staging | internal
  bool require_exact_san = false;
};

struct PolicyManifest {
  std::string organization;
  std::vector<CertInventoryEntry> certificates;
  std::vector<ServiceEndpoint> endpoints;
  std::vector<std::string> forbidden_wildcards;
};

struct PolicyFinding {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW | INFO
  std::string subject;
  std::string pattern_or_host;
  std::string detail;
};

struct EndpointMatchCell {
  std::string endpoint_id;
  std::string fqdn;
  std::string tenant;
  std::vector<std::string> matching_certs;
  std::vector<std::string> matching_patterns;
  bool covered = false;
  bool wildcard_only = false;
  bool cross_tenant_leak = false;
};

struct VerificationReport {
  std::string organization;
  std::vector<EndpointMatchCell> matrix;
  std::vector<PolicyFinding> findings;
  size_t total_certs = 0;
  size_t total_sans = 0;
  size_t wildcard_sans = 0;
  size_t covered_endpoints = 0;
  size_t uncovered_endpoints = 0;
  int score = 100;
  char grade = 'A';
};

// ---------------------------------------------------------------------------
// Authoritative DNS / PSL / IP / RFC 6125 adapters composing ecosystem ports
// (ZERO hand-rolled to_lower, split, PSL table, or IP parser!)
// ---------------------------------------------------------------------------
static std::vector<std::string> split_dns_labels(std::string_view name) {
  if (!name.empty() && name.back() == '.') name.remove_suffix(1);
  return absl::StrSplit(name, '.', absl::SkipEmpty());
}

static bool is_public_suffix(const std::string& domain) {
  const psl_ctx_t* psl = psl_builtin();
  return psl != nullptr && psl_is_public_suffix2(psl, domain.c_str(), PSL_TYPE_ANY | PSL_TYPE_NO_STAR_RULE) != 0;
}

static bool is_ip_literal(const std::string& s) {
  unsigned char addr[16]{};
  return curlx_inet_pton(AF_INET, s.c_str(), addr) == 1 ||
         curlx_inet_pton(AF_INET6, s.c_str(), addr) == 1;
}

// Authoritative RFC 6125 match wrapper calling standalone `ports/curl/vtls-hostcheck`
static bool rfc6125_match(std::string_view san_pattern, std::string_view fqdn) {
  return Curl_cert_hostcheck(san_pattern.data(), san_pattern.size(), fqdn.data(), fqdn.size());
}

// Audit a single SAN DNS pattern against CA/Browser Forum BR & RFC 6125 rules
static void audit_san_pattern(const CertInventoryEntry& cert,
                              const std::string& raw_san,
                              const std::unordered_set<std::string>& forbidden_wc,
                              std::vector<PolicyFinding>& findings) {
  const std::string san = absl::AsciiStrToLower(raw_san);
  if (san.empty()) {
    findings.push_back({"SAN-001", "HIGH", cert.cert_id, raw_san, "Empty DNS SAN entry in certificate"});
    return;
  }
  if (is_ip_literal(san)) {
    findings.push_back({"SAN-002", "HIGH", cert.cert_id, raw_san,
                        "IP address placed in DNS SAN instead of iPAddress SAN (violates RFC 6125 / CA-B BR)"});
    return;
  }
  if (san.size() > 253) {
    findings.push_back({"SAN-003", "MEDIUM", cert.cert_id, raw_san,
                        fmt::format("DNS SAN exceeds RFC 1035 253-byte limit (len={})", san.size())});
  }

  auto labels = split_dns_labels(san);
  if (labels.empty()) return;

  if (san.find('*') != std::string::npos) {
    // Check wildcard placement rules
    if (labels[0] != "*") {
      if (labels[0].find('*') != std::string::npos) {
        findings.push_back({"WC-001", "HIGH", cert.cert_id, raw_san,
                            "Partial-label wildcard (e.g. 'foo*.example.com') rejected by RFC 6125 & Curl_cert_hostcheck"});
      } else {
        findings.push_back({"WC-002", "CRITICAL", cert.cert_id, raw_san,
                            "Non-leftmost wildcard label (e.g. 'api.*.example.com') violates RFC 6125 §6.4.3"});
      }
    }
    // Count total wildcards
    size_t star_count = static_cast<size_t>(std::count(san.begin(), san.end(), '*'));
    if (star_count > 1) {
      findings.push_back({"WC-003", "CRITICAL", cert.cert_id, raw_san,
                          fmt::format("Multiple wildcards ({}) in single SAN are invalid under RFC 6125", star_count)});
    }
    // Check bare TLD or public-suffix wildcard (*.com, *.co.uk, *.amazonaws.com)
    if (labels.size() <= 2) {
      findings.push_back({"WC-004", "CRITICAL", cert.cert_id, raw_san,
                          "Top-level or single-label wildcard (e.g. '*.com') is strictly forbidden by CA/B BR"});
    } else {
      std::string tail = absl::StrJoin(labels.begin() + 1, labels.end(), ".");
      if (is_public_suffix(tail)) {
        findings.push_back({"WC-005", "CRITICAL", cert.cert_id, raw_san,
                            fmt::format("Wildcard directly under public/shared cloud suffix '{}' — subdomain takeover hazard", tail)});
      }
    }
    // Check explicit org forbidden wildcards
    if (forbidden_wc.count(san) > 0) {
      findings.push_back({"WC-006", "HIGH", cert.cert_id, raw_san,
                          "Wildcard SAN explicitly prohibited by organization policy manifest"});
    }
    // Verify Curl_cert_hostcheck actually accepts a synthetic child label for this wildcard
    if (labels.size() >= 3 && labels[0] == "*") {
      std::string probe = "probe-host";
      for (size_t i = 1; i < labels.size(); ++i) probe += "." + labels[i];
      if (!rfc6125_match(san, probe)) {
        findings.push_back({"WC-007", "HIGH", cert.cert_id, raw_san,
                            fmt::format("Curl_cert_hostcheck rejects wildcard pattern even on canonical probe '{}'", probe)});
      }
      // Verify RFC 6125 single-label depth guarantee (must NOT match nested sub.sub)
      std::string deep_probe = "nested." + probe;
      if (rfc6125_match(san, deep_probe)) {
        findings.push_back({"WC-008", "CRITICAL", cert.cert_id, raw_san,
                            "Unexpected multi-level wildcard match detected"});
      }
    }
  }

  // Punycode / IDN mixed-script and internal-TLD checks
  bool has_xn = false;
  for (const auto& lbl : labels) {
    if (lbl.starts_with("xn--")) has_xn = true;
    if (lbl.size() > 63) {
      findings.push_back({"SAN-004", "MEDIUM", cert.cert_id, raw_san,
                          fmt::format("DNS label '{}' exceeds 63-byte RFC 1035 limit", lbl)});
    }
  }
  if (has_xn) {
    findings.push_back({"IDN-001", "INFO", cert.cert_id, raw_san,
                        "Punycode (xn--) IDN SAN present — verify against homoglyph/confusable spoofing inventory"});
  }
  if (!labels.empty()) {
    const std::string& tld = labels.back();
    if (tld == "local" || tld == "internal" || tld == "corp" || tld == "lan") {
      findings.push_back({"SAN-005", "LOW", cert.cert_id, raw_san,
                          fmt::format("Non-public internal TLD '.{}' requires private PKI (rejected by public WebPKI CAs)", tld)});
    }
  }
}

// ---------------------------------------------------------------------------
// YAML Policy Manifest Loader via `ports/yaml-cpp--jbeder`
// ---------------------------------------------------------------------------
PolicyManifest load_policy_yaml_str(const std::string& yaml_text) {
  YAML::Node root = YAML::Load(yaml_text);
  PolicyManifest pm;
  pm.organization = root["organization"] ? root["organization"].as<std::string>() : "Unnamed-Org";

  if (root["forbidden_wildcards"] && root["forbidden_wildcards"].IsSequence()) {
    for (const auto& n : root["forbidden_wildcards"]) {
      pm.forbidden_wildcards.push_back(absl::AsciiStrToLower(n.as<std::string>()));
    }
  }
  if (root["certificates"] && root["certificates"].IsSequence()) {
    for (const auto& c : root["certificates"]) {
      CertInventoryEntry e;
      e.cert_id = c["id"].as<std::string>();
      e.owner_tenant = c["tenant"] ? c["tenant"].as<std::string>() : "shared";
      e.issuer = c["issuer"] ? c["issuer"].as<std::string>() : "Unknown-CA";
      e.days_to_expiry = c["days_to_expiry"] ? c["days_to_expiry"].as<int>() : 90;
      if (c["san_dns"] && c["san_dns"].IsSequence()) {
        for (const auto& s : c["san_dns"]) e.san_dns.push_back(s.as<std::string>());
      }
      if (c["allowed_tenants"] && c["allowed_tenants"].IsSequence()) {
        for (const auto& t : c["allowed_tenants"]) e.allowed_tenants.push_back(t.as<std::string>());
      }
      pm.certificates.push_back(std::move(e));
    }
  }
  if (root["endpoints"] && root["endpoints"].IsSequence()) {
    for (const auto& ep : root["endpoints"]) {
      ServiceEndpoint s;
      s.service_id = ep["id"].as<std::string>();
      s.tenant = ep["tenant"] ? ep["tenant"].as<std::string>() : "default";
      s.fqdn = ep["fqdn"].as<std::string>();
      s.environment = ep["env"] ? ep["env"].as<std::string>() : "prod";
      s.require_exact_san = ep["require_exact_san"] ? ep["require_exact_san"].as<bool>() : false;
      pm.endpoints.push_back(std::move(s));
    }
  }
  return pm;
}

// ---------------------------------------------------------------------------
// Full Multi-Tenant Matrix Verification Engine
// ---------------------------------------------------------------------------
VerificationReport verify_policy(const PolicyManifest& pm) {
  VerificationReport rep;
  rep.organization = pm.organization;
  rep.total_certs = pm.certificates.size();

  std::unordered_set<std::string> forbidden_wc(pm.forbidden_wildcards.begin(), pm.forbidden_wildcards.end());

  // 1. Audit every certificate and its SAN entries
  for (const auto& cert : pm.certificates) {
    if (cert.days_to_expiry <= 0) {
      rep.findings.push_back({"EXP-001", "CRITICAL", cert.cert_id, cert.issuer, "Certificate is EXPIRED"});
    } else if (cert.days_to_expiry <= 14) {
      rep.findings.push_back({"EXP-002", "HIGH", cert.cert_id, cert.issuer,
                              fmt::format("Certificate expires in {} day(s) — urgent renewal required", cert.days_to_expiry)});
    }
    if (cert.san_dns.empty()) {
      rep.findings.push_back({"SAN-000", "HIGH", cert.cert_id, cert.issuer, "Certificate contains zero DNS SAN entries"});
    }
    std::unordered_set<std::string> dup_sans;
    for (const auto& san : cert.san_dns) {
      ++rep.total_sans;
      if (san.find('*') != std::string::npos) ++rep.wildcard_sans;
      std::string low = absl::AsciiStrToLower(san);
      if (!dup_sans.insert(low).second) {
        rep.findings.push_back({"SAN-006", "LOW", cert.cert_id, san, "Duplicate DNS SAN entry in certificate"});
      }
      audit_san_pattern(cert, san, forbidden_wc, rep.findings);
    }
  }

  // 2. Evaluate cross-product matrix: Endpoints x Certificates via `Curl_cert_hostcheck`
  for (const auto& ep : pm.endpoints) {
    EndpointMatchCell cell;
    cell.endpoint_id = ep.service_id;
    cell.fqdn = ep.fqdn;
    cell.tenant = ep.tenant;
    bool has_exact = false;

    for (const auto& cert : pm.certificates) {
      bool cert_matched = false;
      for (const auto& san : cert.san_dns) {
        if (rfc6125_match(san, ep.fqdn)) {
          cert_matched = true;
          cell.matching_patterns.push_back(fmt::format("{}:{}", cert.cert_id, san));
          if (san.find('*') == std::string::npos) has_exact = true;
        }
      }
      if (cert_matched) {
        cell.matching_certs.push_back(cert.cert_id);
        // Tenant isolation check: does another tenant's certificate match this endpoint?
        bool tenant_ok = (cert.owner_tenant == ep.tenant || cert.owner_tenant == "shared" ||
                          std::find(cert.allowed_tenants.begin(), cert.allowed_tenants.end(), ep.tenant) !=
                              cert.allowed_tenants.end());
        if (!tenant_ok) {
          cell.cross_tenant_leak = true;
          rep.findings.push_back({"ISO-001", "CRITICAL", cert.cert_id, ep.fqdn,
                                  fmt::format("Cross-tenant cert blast radius: cert owned by '{}' matches tenant '{}' endpoint '{}'",
                                              cert.owner_tenant, ep.tenant, ep.service_id)});
        }
      }
    }

    cell.covered = !cell.matching_certs.empty();
    cell.wildcard_only = cell.covered && !has_exact;

    if (!cell.covered) {
      ++rep.uncovered_endpoints;
      rep.findings.push_back({"COV-001", ep.environment == "prod" ? "CRITICAL" : "HIGH",
                              ep.service_id, ep.fqdn,
                              fmt::format("Endpoint '{}' ({}) has NO matching certificate SAN", ep.fqdn, ep.environment)});
    } else {
      ++rep.covered_endpoints;
      if (ep.require_exact_san && cell.wildcard_only) {
        rep.findings.push_back({"POL-001", "HIGH", ep.service_id, ep.fqdn,
                                "Endpoint mandates exact SAN pin, but is only matched by a wildcard SAN"});
      }
      if (cell.matching_certs.size() > 1) {
        rep.findings.push_back({"AMB-001", "LOW", ep.service_id, ep.fqdn,
                                fmt::format("Ambiguous SNI coverage: {} certificates match '{}' ({})",
                                            cell.matching_certs.size(), ep.fqdn,
                                            fmt::join(cell.matching_certs, ", "))});
      }
    }
    rep.matrix.push_back(std::move(cell));
  }

  // 3. Adversarial Spoofing Probe Matrix (automated negative-match verification via Curl_cert_hostcheck)
  struct SpoofCase {
    std::string san;
    std::string probe;
    bool expect_match;
    std::string rule;
  };
  const std::vector<SpoofCase> adversarial = {
      {"*.payments.acme.com", "a.b.payments.acme.com", false, "RFC6125-SingleLabelDepth"},
      {"*.payments.acme.com", "payments.acme.com",     false, "RFC6125-ApexNotMatchedByWildcard"},
      {"*foo.acme.com",       "barfoo.acme.com",       false, "RFC6125-RejectPartialWildcard"},
      {"*.acme.com",          "API.ACME.COM",          true,  "RFC6125-CaseInsensitiveDNS"},
      {"*.168.1.1",           "192.168.1.1",           false, "RFC6125-RejectIPv4Wildcard"},
      {"*.xn--bcher-kva.ch",  "shop.xn--bcher-kva.ch", true,  "RFC6125-ValidWildcardOnIDN"},
  };
  for (const auto& sc : adversarial) {
    bool got = rfc6125_match(sc.san, sc.probe);
    if (got != sc.expect_match) {
      rep.findings.push_back({"ADV-001", "CRITICAL", sc.rule, sc.san,
                              fmt::format("Adversarial probe '{}' vs '{}' returned {} (expected {})",
                                          sc.san, sc.probe, got, sc.expect_match)});
    }
  }

  int score = 100;
  for (const auto& f : rep.findings) {
    if (f.severity == "CRITICAL") score -= 25;
    else if (f.severity == "HIGH") score -= 12;
    else if (f.severity == "MEDIUM") score -= 6;
    else if (f.severity == "LOW") score -= 2;
  }
  rep.score = std::max(0, score);
  rep.grade = rep.score >= 90 ? 'A' : rep.score >= 80 ? 'B' : rep.score >= 65 ? 'C' : rep.score >= 50 ? 'D' : 'F';
  return rep;
}

// ---------------------------------------------------------------------------
// Least-Privilege Certificate SAN Partition Planner (Zero Cross-Tenant Blast Radius)
// ---------------------------------------------------------------------------
struct ProposedCertPlan {
  std::string cert_name;
  std::string tenant;
  std::vector<std::string> exact_sans;
  std::vector<std::string> wildcard_sans;
  size_t covered_endpoints = 0;
  bool verified_by_hostcheck = true;
};

static std::string parent_zone_of(std::string_view fqdn) {
  auto dot = fqdn.find('.');
  if (dot == std::string_view::npos) return std::string(fqdn);
  return std::string(fqdn.substr(dot + 1));
}

std::vector<ProposedCertPlan> compute_least_privilege_split(const PolicyManifest& pm,
                                                            size_t wildcard_collapse_threshold = 3) {
  // Group endpoints strictly by tenant so no cert ever straddles tenant boundaries
  std::map<std::string, std::vector<ServiceEndpoint>> by_tenant;
  for (const auto& ep : pm.endpoints) {
    by_tenant[ep.tenant].push_back(ep);
  }
  std::unordered_set<std::string> forbidden(pm.forbidden_wildcards.begin(), pm.forbidden_wildcards.end());

  std::vector<ProposedCertPlan> plans;
  for (const auto& [tenant, eps] : by_tenant) {
    ProposedCertPlan plan;
    plan.cert_name = fmt::format("cert-{}-isolated", tenant);
    plan.tenant = tenant;

    // Count sibling hostnames per parent zone (excluding exact-pin-required endpoints)
    std::map<std::string, std::vector<std::string>> zone_children;
    for (const auto& ep : eps) {
      if (ep.require_exact_san) {
        plan.exact_sans.push_back(ep.fqdn);
      } else {
        zone_children[parent_zone_of(ep.fqdn)].push_back(ep.fqdn);
      }
    }

    for (const auto& [zone, children] : zone_children) {
      std::string candidate_wc = "*." + zone;
      auto zlabels = split_dns_labels(zone);
      bool safe_wc = (zlabels.size() >= 2 &&
                      !is_public_suffix(zone) &&
                      forbidden.count(absl::AsciiStrToLower(candidate_wc)) == 0);
      // Also ensure this wildcard would NOT accidentally match another tenant's endpoint!
      if (safe_wc) {
        for (const auto& other_ep : pm.endpoints) {
          if (other_ep.tenant != tenant && rfc6125_match(candidate_wc, other_ep.fqdn)) {
            safe_wc = false;
            break;
          }
        }
      }
      if (safe_wc && children.size() >= wildcard_collapse_threshold) {
        plan.wildcard_sans.push_back(candidate_wc);
      } else {
        for (const auto& ch : children) plan.exact_sans.push_back(ch);
      }
    }

    std::sort(plan.exact_sans.begin(), plan.exact_sans.end());
    plan.exact_sans.erase(std::unique(plan.exact_sans.begin(), plan.exact_sans.end()), plan.exact_sans.end());
    std::sort(plan.wildcard_sans.begin(), plan.wildcard_sans.end());

    // Self-verify every endpoint in this tenant via authoritative `Curl_cert_hostcheck`
    std::vector<std::string> all_sans = plan.exact_sans;
    all_sans.insert(all_sans.end(), plan.wildcard_sans.begin(), plan.wildcard_sans.end());
    for (const auto& ep : eps) {
      bool matched = std::any_of(all_sans.begin(), all_sans.end(),
                                 [&](const std::string& pat) { return rfc6125_match(pat, ep.fqdn); });
      if (matched) ++plan.covered_endpoints;
      else plan.verified_by_hostcheck = false;
    }
    plans.push_back(std::move(plan));
  }
  return plans;
}

// ---------------------------------------------------------------------------
// Reporting via `tabulate` + `{fmt}` + `nlohmann::json`
// ---------------------------------------------------------------------------
void render_table_report(const VerificationReport& rep) {
  fmt::print("=== X.509 SAN Wildcard Policy Verification ({}) ===\n"
             "Certificates : {} ({} total SANs, {} wildcards)\n"
             "Endpoints    : {} covered / {} uncovered\n"
             "Grade/Score  : {} ({}/100)\n\n",
             rep.organization, rep.total_certs, rep.total_sans, rep.wildcard_sans,
             rep.covered_endpoints, rep.uncovered_endpoints, rep.grade, rep.score);

  tabulate::Table tbl;
  tbl.add_row({"SERVICE", "TENANT", "FQDN", "COVERED", "WILDCARD_ONLY", "LEAK", "MATCHING_CERTS"});
  for (const auto& c : rep.matrix) {
    tbl.add_row({
        c.endpoint_id,
        c.tenant,
        c.fqdn,
        c.covered ? "YES" : "NO",
        c.wildcard_only ? "yes" : "no",
        c.cross_tenant_leak ? "LEAK!" : "ok",
        c.matching_certs.empty() ? "-" : fmt::format("{}", fmt::join(c.matching_certs, ", ")),
    });
  }
  std::cout << tbl << "\n\n";

  fmt::print("Policy Findings ({}):\n", rep.findings.size());
  for (const auto& f : rep.findings) {
    fmt::print("  [{:<8}] {} | {} ({}) -> {}\n", f.severity, f.code, f.subject, f.pattern_or_host, f.detail);
  }
}

json report_to_json(const VerificationReport& rep) {
  json mat = json::array();
  for (const auto& c : rep.matrix) {
    mat.push_back({
        {"service", c.endpoint_id},
        {"tenant", c.tenant},
        {"fqdn", c.fqdn},
        {"covered", c.covered},
        {"wildcard_only", c.wildcard_only},
        {"cross_tenant_leak", c.cross_tenant_leak},
        {"matching_certs", c.matching_certs},
        {"matching_patterns", c.matching_patterns},
    });
  }
  json fnds = json::array();
  for (const auto& f : rep.findings) {
    fnds.push_back({
        {"code", f.code},
        {"severity", f.severity},
        {"subject", f.subject},
        {"target", f.pattern_or_host},
        {"detail", f.detail},
    });
  }
  return json{
      {"organization", rep.organization},
      {"total_certs", rep.total_certs},
      {"total_sans", rep.total_sans},
      {"wildcard_sans", rep.wildcard_sans},
      {"covered_endpoints", rep.covered_endpoints},
      {"uncovered_endpoints", rep.uncovered_endpoints},
      {"score", rep.score},
      {"grade", std::string(1, rep.grade)},
      {"matrix", std::move(mat)},
      {"findings", std::move(fnds)},
  };
}

// ---------------------------------------------------------------------------
// Self-Test
// ---------------------------------------------------------------------------
int run_self_test() {
  static constexpr const char* kSampleYaml = R"YAML(
organization: Acme-Cloud-PKI
forbidden_wildcards:
  - "*.prod.acme.example"
certificates:
  - id: cert-payments-edge
    tenant: payments
    issuer: DigiCert-G2
    days_to_expiry: 45
    san_dns:
      - "checkout.payments.acme.example"
      - "*.payments.acme.example"
  - id: cert-overbroad-wildcard
    tenant: marketing
    issuer: Internal-Staging-CA
    days_to_expiry: 10
    san_dns:
      - "*.acme.example"
      - "*.amazonaws.com"
      - "api*.marketing.acme.example"
      - "10.0.0.5"
      - "*.prod.acme.example"
endpoints:
  - id: checkout-api
    tenant: payments
    fqdn: "checkout.payments.acme.example"
    env: prod
    require_exact_san: true
  - id: ledger-worker
    tenant: payments
    fqdn: "ledger.payments.acme.example"
    env: prod
    require_exact_san: true
  - id: billing-portal
    tenant: billing
    fqdn: "billing.acme.example"
    env: prod
  - id: deep-nested-service
    tenant: payments
    fqdn: "v2.canary.payments.acme.example"
    env: prod
)YAML";

  auto pm = load_policy_yaml_str(kSampleYaml);
  auto rep = verify_policy(pm);
  render_table_report(rep);

  auto has = [&](std::string_view code) {
    return std::any_of(rep.findings.begin(), rep.findings.end(),
                       [&](const PolicyFinding& f) { return f.code == code; });
  };
  for (const char* req : {"WC-001", "WC-005", "WC-006", "SAN-002", "EXP-002", "ISO-001", "COV-001", "POL-001"}) {
    if (!has(req)) {
      fmt::print(stderr, "FAIL: expected finding {} not raised\n", req);
      return 1;
    }
  }
  if (has("ADV-001")) {
    fmt::print(stderr, "FAIL: adversarial RFC 6125 hostcheck probe failed\n");
    return 1;
  }
  auto j = report_to_json(rep);
  if (j["matrix"].size() != 4 || j["uncovered_endpoints"].get<size_t>() != 1) {
    fmt::print(stderr, "FAIL: unexpected matrix/uncovered count in JSON report\n");
    return 1;
  }

  auto plans = compute_least_privilege_split(pm, 2);
  if (plans.size() != 2 ||
      !std::all_of(plans.begin(), plans.end(), [](const ProposedCertPlan& p) { return p.verified_by_hostcheck; })) {
    fmt::print(stderr, "FAIL: least-privilege split verification failed\n");
    return 1;
  }

  fmt::print("\nSELF-TEST PASSED (RFC 6125 Curl_cert_hostcheck, CA/B BR wildcard rules, cross-tenant leak, least-privilege split & tabulate/yaml-cpp/JSON verified).\n");
  return 0;
}

}  // namespace san_policy

int main(int argc, char** argv) {
  CLI::App app{"X.509 SAN Wildcard Policy Verifier & Multi-Tenant Domain Matrix Auditor"};
  app.require_subcommand(0, 1);

  bool self_test_flag = false;
  app.add_flag("--self-test", self_test_flag, "Run built-in verification suite");

  // Subcommand: verify (YAML policy manifest)
  auto* verify_cmd = app.add_subcommand("verify", "Audit a YAML certificate & endpoint policy manifest");
  std::string manifest_path;
  bool json_out = false;
  verify_cmd->add_option("manifest", manifest_path, "Path to policy YAML manifest")->required();
  verify_cmd->add_flag("--json,-j", json_out, "Output structured JSON report");

  // Subcommand: suggest-split (generate least-privilege per-tenant SAN partition)
  auto* split_cmd = app.add_subcommand("suggest-split", "Propose zero-leak per-tenant certificate SAN split verified by Curl_cert_hostcheck");
  std::string split_manifest;
  size_t wc_threshold = 3;
  split_cmd->add_option("manifest", split_manifest, "Path to policy YAML manifest")->required();
  split_cmd->add_option("--wildcard-threshold,-w", wc_threshold, "Min sibling endpoints in same zone to collapse into wildcard");

  // Subcommand: match (quick RFC 6125 SAN vs hostname check)
  auto* match_cmd = app.add_subcommand("match", "Check whether a SAN pattern matches one or more hostnames via Curl_cert_hostcheck");
  std::string san_pat;
  std::vector<std::string> hosts;
  match_cmd->add_option("pattern", san_pat, "Certificate SAN DNS pattern (e.g. '*.api.example.com')")->required();
  match_cmd->add_option("hosts", hosts, "Target hostname(s) to verify")->required();

  auto* selftest_cmd = app.add_subcommand("selftest", "Run built-in verification suite");

  CLI11_PARSE(app, argc, argv);

  if (self_test_flag || selftest_cmd->parsed()) {
    return san_policy::run_self_test();
  }
  if (match_cmd->parsed()) {
    bool all_ok = true;
    for (const auto& h : hosts) {
      bool ok = Curl_cert_hostcheck(san_pat.data(), san_pat.size(), h.data(), h.size());
      fmt::print("{:<8} pattern='{}'  host='{}'\n", ok ? "MATCH" : "REJECT", san_pat, h);
      all_ok = all_ok && ok;
    }
    return all_ok ? 0 : 1;
  }
  if (split_cmd->parsed()) {
    std::ifstream ifs(split_manifest);
    if (!ifs) {
      fmt::print(stderr, "ERROR: cannot open manifest '{}'\n", split_manifest);
      return 2;
    }
    std::string content((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    auto pm = san_policy::load_policy_yaml_str(content);
    auto plans = san_policy::compute_least_privilege_split(pm, wc_threshold);
    nlohmann::json out = nlohmann::json::array();
    for (const auto& p : plans) {
      out.push_back({{"cert_name", p.cert_name}, {"tenant", p.tenant},
                     {"exact_sans", p.exact_sans}, {"wildcard_sans", p.wildcard_sans},
                     {"covered_endpoints", p.covered_endpoints},
                     {"verified", p.verified_by_hostcheck}});
    }
    fmt::print("{}\n", out.dump(2));
    return 0;
  }
  if (verify_cmd->parsed()) {
    std::ifstream ifs(manifest_path);
    if (!ifs) {
      fmt::print(stderr, "ERROR: cannot open manifest '{}'\n", manifest_path);
      return 2;
    }
    std::string content((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
    auto pm = san_policy::load_policy_yaml_str(content);
    auto rep = san_policy::verify_policy(pm);
    if (json_out) fmt::print("{}\n", san_policy::report_to_json(rep).dump(2));
    else san_policy::render_table_report(rep);
    return rep.score < 60 ? 1 : 0;
  }

  fmt::print("{}", app.help());
  return 0;
}
