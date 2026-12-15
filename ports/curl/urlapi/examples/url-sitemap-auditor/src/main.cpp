// url-sitemap-auditor: Pre-Cutover Domain-Migration SEO Sitemap, Redirect-Graph & URL Security Auditor.
// Independent workspace project demonstrating standalone `ports/curl/urlapi` (ZERO libcurl!).
//
// ZERO solved-library wheel reinvention — every generic algorithm is delegated to a dedicated port:
//   - RFC 3986 parse/resolve/canonicalize  -> `ports/curl/urlapi`
//   - IPv4/IPv6 CIDR SSRF classification   -> `ports/curl/noproxy` (`Curl_cidr4_match`/`Curl_cidr6_match`)
//   - XML <urlset>/<sitemapindex> DOM      -> `ports/pugixml--zeux`
//   - Mozilla Public Suffix List           -> `ports/libpsl--rockdaboot`
//   - Redirect-graph SCC cycle detection   -> `ports/boost--boostorg/graph` (`boost::strong_components`)
//   - RFC 9309 robots.txt crawl evaluation -> `ports/robotstxt--google` (`googlebot::RobotsMatcher`)
//   - Strings / CLI / JSON / Format / Tbl  -> `abseil/strings`, `CLI11`, `nlohmann::json`, `{fmt}`, `tabulate`
//
// Unique composite application problem solved:
//   Verifies website domain-migration cutover readiness before flipping DNS/CDN rules by correlating
//   legacy XML sitemaps, proposed redirect maps, target XML sitemaps, hreflang reciprocity pairs,
//   robots.txt crawl rules, and URL security invariants (SSRF, open-redirect, TLS downgrade, cycles).

#include <algorithm>
#include <array>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <map>
#include <optional>
#include <ranges>
#include <set>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

#include <CLI/CLI.hpp>
#include <absl/strings/ascii.h>
#include <absl/strings/match.h>
#include <absl/strings/str_join.h>
#include <absl/strings/str_split.h>
#include <boost/graph/adjacency_list.hpp>
#include <boost/graph/strong_components.hpp>
#include <fmt/core.h>
#include <fmt/format.h>
#include <libpsl.h>
#include <nlohmann/json.hpp>
#include <pugixml.hpp>
#include <robots.h>
#include <tabulate/table.hpp>

#include <curl/curl.h>
#include <curl/urlapi.h>
#include <curl_atom/noproxy.h>

namespace migration_audit {

using json = nlohmann::json;

struct Finding {
  std::string rule_id;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW
  std::string url;
  std::string detail;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(Finding, rule_id, severity, url, detail)

struct QueryParam {
  std::string key;
  std::string value;
  bool has_equals = false;
};

struct HreflangLink {
  std::string lang;
  std::string href_raw;
  std::string href_canonical;
};

struct SitemapMeta {
  std::string lastmod;
  std::string changefreq;
  std::optional<double> priority;
  std::vector<HreflangLink> alternates;
};

struct ParsedUrl {
  std::string raw;
  std::string resolved;
  std::string canonical;
  std::string scheme;
  std::string user;
  std::string password;
  std::string host;
  std::string registrable_domain;
  std::string port;
  std::string path;
  std::string query;
  std::vector<QueryParam> params;
  std::vector<std::string> stripped_trackers;
  std::optional<SitemapMeta> sitemap_meta;
  bool valid = false;
  std::string error;
};

struct RedirectEdge {
  std::string from_raw;
  std::string to_raw;
  std::string from_canonical;
  std::string to_canonical;
};

struct CutoverConfig {
  std::string base_url = "https://example.com/";
  std::string robots_agent = "Googlebot";
  bool strip_trackers = true;
  bool sort_query = true;
  bool fail_on_high = false;
  size_t max_url_length = 2048;
  size_t max_redirect_hops = 3;
  std::vector<std::string> allowed_hosts;
};

struct CutoverTrace {
  std::string legacy_url;
  std::string final_url;
  size_t hops = 0;
  bool lands_in_target_sitemap = false;
  bool looped = false;
  bool tls_downgraded = false;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(CutoverTrace, legacy_url, final_url, hops,
                                   lands_in_target_sitemap, looped, tls_downgraded)

struct AuditReport {
  std::vector<ParsedUrl> urls;
  std::vector<RedirectEdge> edges;
  std::vector<Finding> findings;
  std::vector<std::vector<std::string>> redirect_sccs;
  std::vector<CutoverTrace> cutover_traces;
  std::map<std::string, size_t> host_counts;
  size_t valid_count = 0;
  size_t invalid_count = 0;
  size_t duplicate_canonical_count = 0;
  size_t total_trackers_stripped = 0;
  size_t robots_conflicts = 0;
  size_t hreflang_broken_reciprocity = 0;
  size_t cutover_orphans = 0;
};

// ---------------------------------------------------------------------------
// RAII wrapper around `CURLU*` (`ports/curl/urlapi`)
// ---------------------------------------------------------------------------
class CurlUrlHandle {
 public:
  CurlUrlHandle() : h_(curl_url()) {}
  explicit CurlUrlHandle(CURLU* raw) : h_(raw) {}
  ~CurlUrlHandle() { if (h_) curl_url_cleanup(h_); }
  CurlUrlHandle(const CurlUrlHandle&) = delete;
  CurlUrlHandle& operator=(const CurlUrlHandle&) = delete;
  CurlUrlHandle(CurlUrlHandle&& o) noexcept : h_(o.h_) { o.h_ = nullptr; }
  CurlUrlHandle& operator=(CurlUrlHandle&& o) noexcept {
    if (this != &o) { if (h_) curl_url_cleanup(h_); h_ = o.h_; o.h_ = nullptr; }
    return *this;
  }

  explicit operator bool() const { return h_ != nullptr; }
  CurlUrlHandle dup() const { return CurlUrlHandle(h_ ? curl_url_dup(h_) : nullptr); }

  std::optional<std::string> get(CURLUPart part, unsigned int flags = 0) const {
    if (!h_) return std::nullopt;
    char* out = nullptr;
    if (curl_url_get(h_, part, &out, flags) != CURLUE_OK || !out) return std::nullopt;
    std::string res(out);
    curl_free(out);
    return res;
  }

  CURLUcode set(CURLUPart part, const char* val, unsigned int flags = 0) {
    return h_ ? curl_url_set(h_, part, val, flags) : CURLUE_OUT_OF_MEMORY;
  }

 private:
  CURLU* h_ = nullptr;
};

// ---------------------------------------------------------------------------
// Domain Policy Adapters delegating to `libpsl` & `ports/curl/noproxy`
// ---------------------------------------------------------------------------
static std::string registrable_domain_of(const std::string& host) {
  const psl_ctx_t* psl = psl_builtin();
  if (!psl || host.empty()) return host;
  const char* reg = psl_registrable_domain(psl, host.c_str());
  return reg ? std::string(reg) : host;
}

static std::optional<std::string> classify_ssrf_host(std::string_view raw_host) {
  std::string h = absl::AsciiStrToLower(raw_host);
  if (h.size() >= 2 && h.front() == '[' && h.back() == ']') h = h.substr(1, h.size() - 2);
  if (h == "localhost" || absl::EndsWith(h, ".localhost") || h == "ip6-localhost") return "loopback hostname";
  if (h == "metadata.google.internal" || h == "metadata.goog" || h == "instance-data") return "cloud metadata hostname";

  struct CidrRule { const char* net; unsigned int bits; bool v6; const char* label; };
  static constexpr CidrRule kSsrfCidrs[] = {
      {"169.254.169.254", 32, false, "cloud metadata endpoint (169.254.169.254/32)"},
      {"169.254.0.0",     16, false, "IPv4 link-local (169.254.0.0/16)"},
      {"127.0.0.0",        8, false, "IPv4 loopback (127.0.0.0/8)"},
      {"10.0.0.0",         8, false, "RFC1918 private (10.0.0.0/8)"},
      {"172.16.0.0",      12, false, "RFC1918 private (172.16.0.0/12)"},
      {"192.168.0.0",     16, false, "RFC1918 private (192.168.0.0/16)"},
      {"100.64.0.0",      10, false, "CGNAT shared space (100.64.0.0/10)"},
      {"0.0.0.0",          8, false, "unspecified IPv4 (0.0.0.0/8)"},
      {"::1",            128, true,  "IPv6 loopback (::1/128)"},
      {"fe80::",          10, true,  "IPv6 link-local (fe80::/10)"},
      {"fc00::",           7, true,  "IPv6 unique-local (fc00::/7)"},
      {"fd00:ec2::254",  128, true,  "AWS IPv6 IMDS (fd00:ec2::254/128)"},
  };
  for (const auto& rule : kSsrfCidrs) {
    bool hit = rule.v6 ? Curl_cidr6_match(h.c_str(), rule.net, rule.bits)
                       : Curl_cidr4_match(h.c_str(), rule.net, rule.bits);
    if (hit) return std::string(rule.label);
  }
  return std::nullopt;
}

static bool is_tracking_param(std::string_view key) {
  static const std::unordered_set<std::string> kTrackers = {
      "fbclid", "gclid", "dclid", "msclkid", "mc_cid", "mc_eid", "yclid", "_hsenc", "_hsmi", "igshid", "spm", "si"};
  std::string low = absl::AsciiStrToLower(key);
  return absl::StartsWith(low, "utm_") || kTrackers.contains(low);
}

static bool is_redirect_param(std::string_view key) {
  static const std::unordered_set<std::string> kKeys = {
      "next", "redirect", "redirect_uri", "redirect_url", "return", "return_to",
      "return_url", "continue", "dest", "destination", "goto", "target", "url", "callback"};
  return kKeys.contains(absl::AsciiStrToLower(key));
}

static bool is_relative_reference(std::string_view s) {
  if (s.empty() || s[0] == '/' || s[0] == '.' || s[0] == '?' || s[0] == '#') return true;
  auto colon = s.find(':');
  if (colon == std::string_view::npos) return true;
  auto prefix = s.substr(0, colon);
  return !std::isalpha(static_cast<unsigned char>(prefix[0])) ||
         !std::ranges::all_of(prefix.substr(1), [](unsigned char c) {
           return std::isalnum(c) || c == '+' || c == '-' || c == '.';
         });
}

// ---------------------------------------------------------------------------
// RFC 3986 Canonicalizer via `ports/curl/urlapi`
// ---------------------------------------------------------------------------
ParsedUrl parse_and_canonicalize(const std::string& raw,
                                 const CurlUrlHandle* base_handle,
                                 const CutoverConfig& cfg,
                                 std::optional<SitemapMeta> smeta = std::nullopt) {
  ParsedUrl pu;
  pu.raw = raw;
  pu.sitemap_meta = std::move(smeta);

  CurlUrlHandle h = (is_relative_reference(raw) && base_handle && *base_handle)
                        ? base_handle->dup()
                        : CurlUrlHandle();
  if (!h) { pu.error = "CURLU allocation failed"; return pu; }

  CURLUcode rc = h.set(CURLUPART_URL, raw.c_str(), CURLU_NON_SUPPORT_SCHEME | CURLU_ALLOW_SPACE);
  if (rc != CURLUE_OK) {
    pu.error = fmt::format("curl_url_set failed (code={})", static_cast<int>(rc));
    return pu;
  }

  pu.valid = true;
  pu.resolved = h.get(CURLUPART_URL).value_or(raw);
  pu.scheme = absl::AsciiStrToLower(h.get(CURLUPART_SCHEME).value_or(""));
  pu.user = h.get(CURLUPART_USER).value_or("");
  pu.password = h.get(CURLUPART_PASSWORD).value_or("");
  pu.host = absl::AsciiStrToLower(h.get(CURLUPART_HOST).value_or(""));
  pu.registrable_domain = registrable_domain_of(pu.host);
  pu.port = h.get(CURLUPART_PORT).value_or("");
  pu.path = h.get(CURLUPART_PATH).value_or("/");
  pu.query = h.get(CURLUPART_QUERY).value_or("");

  CurlUrlHandle canon = h.dup();
  if (!pu.scheme.empty()) canon.set(CURLUPART_SCHEME, pu.scheme.c_str(), CURLU_NON_SUPPORT_SCHEME);
  if (!pu.host.empty()) canon.set(CURLUPART_HOST, pu.host.c_str(), 0);
  canon.set(CURLUPART_FRAGMENT, nullptr, 0);

  if (!pu.query.empty()) {
    std::vector<QueryParam> kept;
    for (std::string_view part : absl::StrSplit(pu.query, '&', absl::SkipEmpty())) {
      auto eq = part.find('=');
      QueryParam qp{std::string(eq == std::string_view::npos ? part : part.substr(0, eq)),
                    eq == std::string_view::npos ? std::string{} : std::string(part.substr(eq + 1)),
                    eq != std::string_view::npos};
      if (cfg.strip_trackers && is_tracking_param(qp.key)) pu.stripped_trackers.push_back(qp.key);
      else kept.push_back(std::move(qp));
    }
    pu.params = kept;
    if (cfg.sort_query) {
      std::ranges::stable_sort(kept, [](const QueryParam& a, const QueryParam& b) {
        return std::tie(a.key, a.value) < std::tie(b.key, b.value);
      });
    }
    canon.set(CURLUPART_QUERY, nullptr, 0);
    for (const auto& qp : kept) {
      std::string piece = qp.has_equals ? fmt::format("{}={}", qp.key, qp.value) : qp.key;
      canon.set(CURLUPART_QUERY, piece.c_str(), CURLU_APPENDQUERY);
    }
  }
  pu.canonical = canon.get(CURLUPART_URL, CURLU_NO_DEFAULT_PORT).value_or(pu.resolved);

  if (pu.sitemap_meta) {
    for (auto& alt : pu.sitemap_meta->alternates) {
      auto alt_p = parse_and_canonicalize(alt.href_raw, base_handle, cfg);
      if (alt_p.valid) alt.href_canonical = alt_p.canonical;
    }
  }
  return pu;
}

// ---------------------------------------------------------------------------
// Sitemap & Redirect-Map Ingestion via `pugixml`
// ---------------------------------------------------------------------------
struct RawInputItem {
  std::string url;
  std::optional<SitemapMeta> meta;
};

void ingest_input(std::string_view content,
                  std::vector<RawInputItem>& items,
                  std::vector<std::pair<std::string, std::string>>& edges) {
  pugi::xml_document doc;
  if (doc.load_buffer(content.data(), content.size())) {
    if (auto urlset = doc.child("urlset")) {
      for (auto u : urlset.children("url")) {
        std::string loc(absl::StripAsciiWhitespace(u.child_value("loc")));
        if (loc.empty()) continue;
        SitemapMeta sm;
        sm.lastmod = std::string(absl::StripAsciiWhitespace(u.child_value("lastmod")));
        sm.changefreq = std::string(absl::StripAsciiWhitespace(u.child_value("changefreq")));
        if (auto p = u.child("priority"); p && *p.child_value()) sm.priority = p.text().as_double();
        for (auto lnk : u.children("xhtml:link")) {
          if (std::string_view(lnk.attribute("rel").value()) == "alternate") {
            std::string href(absl::StripAsciiWhitespace(lnk.attribute("href").value()));
            std::string lang(absl::StripAsciiWhitespace(lnk.attribute("hreflang").value()));
            if (!href.empty()) sm.alternates.push_back({lang, href, ""});
          }
        }
        items.push_back({loc, std::move(sm)});
      }
      return;
    }
    if (auto smidx = doc.child("sitemapindex")) {
      for (auto s : smidx.children("sitemap")) {
        std::string loc(absl::StripAsciiWhitespace(s.child_value("loc")));
        if (!loc.empty()) items.push_back({loc, SitemapMeta{s.child_value("lastmod"), "", std::nullopt, {}}});
      }
      return;
    }
  }

  for (std::string_view line : absl::StrSplit(content, '\n')) {
    std::string_view t = absl::StripAsciiWhitespace(line);
    if (t.empty() || t.front() == '#') continue;
    if (auto arrow = t.find("->"); arrow != std::string_view::npos) {
      std::string lhs(absl::StripAsciiWhitespace(t.substr(0, arrow)));
      std::string rhs(absl::StripAsciiWhitespace(t.substr(arrow + 2)));
      if (!lhs.empty() && !rhs.empty()) {
        items.push_back({lhs, std::nullopt});
        items.push_back({rhs, std::nullopt});
        edges.emplace_back(lhs, rhs);
      }
    } else {
      items.push_back({std::string(t), std::nullopt});
    }
  }
}

// ---------------------------------------------------------------------------
// Redirect Cycle Analysis via `Boost.Graph` (`boost::strong_components`)
// ---------------------------------------------------------------------------
static std::vector<std::vector<std::string>> detect_redirect_cycles_bgl(
    const std::vector<RedirectEdge>& edges) {
  using Graph = boost::adjacency_list<boost::vecS, boost::vecS, boost::directedS>;
  std::unordered_map<std::string, size_t> id_of;
  std::vector<std::string> names;
  auto intern = [&](const std::string& s) {
    auto [it, inserted] = id_of.emplace(s, names.size());
    if (inserted) names.push_back(s);
    return it->second;
  };

  std::vector<std::pair<size_t, size_t>> edge_ids;
  std::unordered_set<size_t> self_loops;
  for (const auto& e : edges) {
    if (e.from_canonical.empty() || e.to_canonical.empty()) continue;
    size_t u = intern(e.from_canonical);
    size_t v = intern(e.to_canonical);
    edge_ids.emplace_back(u, v);
    if (u == v) self_loops.insert(u);
  }
  if (names.empty()) return {};

  Graph g(names.size());
  for (auto [u, v] : edge_ids) boost::add_edge(u, v, g);

  std::vector<int> comp(names.size(), 0);
  int num_comps = boost::strong_components(g, comp.data());

  std::vector<std::vector<size_t>> buckets(static_cast<size_t>(num_comps));
  for (size_t i = 0; i < names.size(); ++i) buckets[static_cast<size_t>(comp[i])].push_back(i);

  std::vector<std::vector<std::string>> cycles;
  for (const auto& b : buckets) {
    if (b.size() > 1 || (b.size() == 1 && self_loops.contains(b[0]))) {
      std::vector<std::string> cycle;
      cycle.reserve(b.size());
      for (size_t idx : b) cycle.push_back(names[idx]);
      cycles.push_back(std::move(cycle));
    }
  }
  return cycles;
}

// ---------------------------------------------------------------------------
// Core Pre-Cutover Domain-Migration Verification Pipeline
// ---------------------------------------------------------------------------
static void audit_url_invariants(const ParsedUrl& pu,
                                 const CutoverConfig& cfg,
                                 const std::unordered_set<std::string>& allow_set,
                                 const std::string& robots_txt,
                                 AuditReport& rep) {
  auto& out = rep.findings;
  if (!pu.valid) {
    out.push_back({"URL-001", "HIGH", pu.raw, fmt::format("Malformed RFC 3986 URL: {}", pu.error)});
    return;
  }
  if (!pu.user.empty() || !pu.password.empty()) {
    out.push_back({"URL-002", "CRITICAL", pu.resolved,
                   fmt::format("Embedded authority credentials (user='{}')", pu.user)});
  }
  if (auto ssrf = classify_ssrf_host(pu.host)) {
    out.push_back({"URL-003", "CRITICAL", pu.resolved, fmt::format("SSRF host '{}' ({})", pu.host, *ssrf)});
  }

  static constexpr std::array<std::string_view, 9> kSens = {
      "/login", "/signin", "/auth", "/oauth", "/token", "/admin", "/api/", "/password", "/checkout"};
  bool sensitive = std::ranges::any_of(kSens, [&](std::string_view p) { return absl::StrContainsIgnoreCase(pu.path, p); });
  if (pu.scheme == "http" && sensitive) {
    out.push_back({"URL-004", "HIGH", pu.resolved, fmt::format("Sensitive path '{}' over cleartext http://", pu.path)});
  } else if (pu.scheme == "http") {
    out.push_back({"URL-005", "LOW", pu.resolved, "Cleartext http:// URL — upgrade to https://"});
  }
  if (pu.scheme == "javascript" || pu.scheme == "data" || pu.scheme == "file") {
    out.push_back({"URL-006", "HIGH", pu.resolved, fmt::format("High-risk non-web URI scheme '{}:'", pu.scheme)});
  }

  for (const auto& qp : pu.params) {
    if (!is_redirect_param(qp.key)) continue;
    std::string_view v = absl::StripAsciiWhitespace(qp.value);
    bool external = absl::StartsWith(v, "//");
    if (!external && absl::StrContains(v, "://")) {
      CurlUrlHandle probe;
      if (probe && probe.set(CURLUPART_URL, std::string(v).c_str(), CURLU_NON_SUPPORT_SCHEME) == CURLUE_OK) {
        std::string thost = absl::AsciiStrToLower(probe.get(CURLUPART_HOST).value_or(""));
        external = !thost.empty() && registrable_domain_of(thost) != pu.registrable_domain;
      }
    }
    if (external) {
      out.push_back({"URL-007", "HIGH", pu.resolved,
                     fmt::format("Cross-site open-redirect param '{}' -> '{}'", qp.key, v)});
    }
  }
  if (absl::StrContains(pu.raw, "/../") || absl::StrContainsIgnoreCase(pu.raw, "%2e%2e")) {
    out.push_back({"URL-008", "MEDIUM", pu.raw, fmt::format("Dot-segment traversal normalized to '{}'", pu.path)});
  }
  if (pu.resolved.size() > cfg.max_url_length) {
    out.push_back({"URL-010", "MEDIUM", pu.resolved.substr(0, 80) + "...",
                   fmt::format("URL length {} exceeds limit {}", pu.resolved.size(), cfg.max_url_length)});
  }
  if (!allow_set.empty() && !pu.host.empty() && !allow_set.contains(pu.host)) {
    out.push_back({"URL-011", "MEDIUM", pu.resolved, fmt::format("Host '{}' outside allowed inventory", pu.host)});
  }

  // RFC 9309 robots.txt vs sitemap conflict check via `googlebot::RobotsMatcher`
  if (pu.sitemap_meta && !robots_txt.empty()) {
    googlebot::RobotsMatcher matcher;
    if (!matcher.OneAgentAllowedByRobots(robots_txt, cfg.robots_agent, pu.canonical)) {
      ++rep.robots_conflicts;
      out.push_back({"SEO-001", "MEDIUM", pu.canonical,
                     fmt::format("Sitemap URL blocked by robots.txt for agent '{}'", cfg.robots_agent)});
    }
  }
  if (pu.sitemap_meta && pu.sitemap_meta->priority &&
      (*pu.sitemap_meta->priority < 0.0 || *pu.sitemap_meta->priority > 1.0)) {
    out.push_back({"SEO-002", "LOW", pu.canonical,
                   fmt::format("Sitemap <priority> {:.2f} outside [0.0, 1.0]", *pu.sitemap_meta->priority)});
  }
}

AuditReport audit_domain_migration(const std::vector<RawInputItem>& legacy_items,
                                   const std::vector<std::pair<std::string, std::string>>& raw_edges,
                                   const std::vector<RawInputItem>& target_sitemap_items,
                                   const std::string& robots_txt,
                                   const CutoverConfig& cfg) {
  AuditReport rep;
  CurlUrlHandle base;
  if (!cfg.base_url.empty()) base.set(CURLUPART_URL, cfg.base_url.c_str(), CURLU_NON_SUPPORT_SCHEME);

  std::unordered_set<std::string> allow_set;
  for (const auto& h : cfg.allowed_hosts) allow_set.insert(absl::AsciiStrToLower(h));

  std::unordered_map<std::string, std::string> raw_to_canon;
  std::unordered_map<std::string, size_t> canon_freq;
  std::unordered_map<std::string, std::unordered_set<std::string>> hreflang_links;

  for (const auto& it : legacy_items) {
    auto pu = parse_and_canonicalize(it.url, &base, cfg, it.meta);
    audit_url_invariants(pu, cfg, allow_set, robots_txt, rep);
    if (pu.valid) {
      ++rep.valid_count;
      ++rep.host_counts[pu.host];
      rep.total_trackers_stripped += pu.stripped_trackers.size();
      raw_to_canon[it.url] = pu.canonical;
      if (++canon_freq[pu.canonical] == 2) {
        ++rep.duplicate_canonical_count;
        rep.findings.push_back({"HYG-001", "LOW", pu.canonical, "Multiple URLs collapse to same canonical identity"});
      }
      if (pu.sitemap_meta) {
        for (const auto& alt : pu.sitemap_meta->alternates) {
          if (!alt.href_canonical.empty()) hreflang_links[pu.canonical].insert(alt.href_canonical);
        }
      }
    } else {
      ++rep.invalid_count;
    }
    rep.urls.push_back(std::move(pu));
  }

  // Verify hreflang bidirectional reciprocity across localized sitemap URLs
  for (const auto& [src, targets] : hreflang_links) {
    for (const auto& dst : targets) {
      if (dst == src) continue;
      if (!hreflang_links.contains(dst) || !hreflang_links[dst].contains(src)) {
        ++rep.hreflang_broken_reciprocity;
        rep.findings.push_back({"SEO-003", "MEDIUM", src,
                                fmt::format("Non-reciprocal hreflang alternate '{}' does not link back", dst)});
      }
    }
  }

  // Canonicalize target-domain sitemap inventory for cutover reachability checks
  std::unordered_set<std::string> target_canon_set;
  for (const auto& t : target_sitemap_items) {
    auto tp = parse_and_canonicalize(t.url, &base, cfg, t.meta);
    if (tp.valid) target_canon_set.insert(tp.canonical);
  }

  // Build redirect graph & check TLS downgrades
  std::unordered_map<std::string, std::string> next_hop;
  for (const auto& [lhs, rhs] : raw_edges) {
    std::string fc = raw_to_canon.contains(lhs) ? raw_to_canon[lhs] : parse_and_canonicalize(lhs, &base, cfg).canonical;
    std::string tc = raw_to_canon.contains(rhs) ? raw_to_canon[rhs] : parse_and_canonicalize(rhs, &base, cfg).canonical;
    rep.edges.push_back({lhs, rhs, fc, tc});
    if (!fc.empty() && !tc.empty()) {
      next_hop[fc] = tc;
      if (absl::StartsWith(fc, "https://") && absl::StartsWith(tc, "http://")) {
        rep.findings.push_back({"RED-001", "CRITICAL", fc, fmt::format("TLS downgrade HTTPS -> HTTP ({})", tc)});
      }
    }
  }

  // Delegate cycle detection to Boost.Graph `boost::strong_components`
  rep.redirect_sccs = detect_redirect_cycles_bgl(rep.edges);
  for (const auto& scc : rep.redirect_sccs) {
    rep.findings.push_back({"RED-002", "CRITICAL", scc.front(),
                            fmt::format("Redirect cycle SCC ({} nodes): {}", scc.size(), absl::StrJoin(scc, " -> "))});
  }

  // Trace every redirect source to final landing URL & verify target-sitemap cutover coverage
  for (const auto& [start, _] : next_hop) {
    CutoverTrace tr{start, start, 0, false, false, false};
    std::unordered_set<std::string> seen = {start};
    while (next_hop.contains(tr.final_url)) {
      const std::string& nxt = next_hop[tr.final_url];
      if (absl::StartsWith(tr.final_url, "https://") && absl::StartsWith(nxt, "http://")) tr.tls_downgraded = true;
      if (!seen.insert(nxt).second) { tr.looped = true; break; }
      tr.final_url = nxt;
      if (++tr.hops > 64) { tr.looped = true; break; }
    }
    if (!tr.looped && tr.hops > cfg.max_redirect_hops) {
      rep.findings.push_back({"RED-003", "MEDIUM", start,
                              fmt::format("Redirect chain depth {} > max_hops={} (lands at {})",
                                          tr.hops, cfg.max_redirect_hops, tr.final_url)});
    }
    if (!target_canon_set.empty() && !tr.looped) {
      tr.lands_in_target_sitemap = target_canon_set.contains(tr.final_url);
      if (!tr.lands_in_target_sitemap) {
        ++rep.cutover_orphans;
        rep.findings.push_back({"MIG-001", "HIGH", start,
                                fmt::format("Cutover orphan: redirect lands on '{}' which is absent from target sitemap",
                                            tr.final_url)});
      }
    }
    rep.cutover_traces.push_back(std::move(tr));
  }
  return rep;
}

void render_report(const AuditReport& rep) {
  fmt::print("=== Domain-Migration Cutover & URL Security Audit ===\n"
             "URLs: {} (valid={}, dup_canon={}, trackers_stripped={}) | Redirects: {} (cycles={}, orphans={})\n"
             "SEO : robots_conflicts={} | broken_hreflang_reciprocity={}\n\n",
             rep.urls.size(), rep.valid_count, rep.duplicate_canonical_count, rep.total_trackers_stripped,
             rep.edges.size(), rep.redirect_sccs.size(), rep.cutover_orphans,
             rep.robots_conflicts, rep.hreflang_broken_reciprocity);
  tabulate::Table tbl;
  tbl.add_row({"SEVERITY", "RULE", "URL", "DETAIL"});
  for (const auto& f : rep.findings) tbl.add_row({f.severity, f.rule_id, f.url.substr(0, 48), f.detail});
  std::cout << tbl << "\n";
}

int run_self_test() {
  static constexpr const char* kLegacyAndRedirects = R"(
https://Portal.Example.COM:443/docs/../guide?z=2&utm_source=news&a=1&fbclid=abc#top
https://portal.example.com/guide?a=1&z=2
/api/v1/status?format=json
http://portal.example.com/login?next=https://evil.attacker.tld/phish
https://admin:s3cr3t@portal.example.com/admin/panel
http://169.254.169.254/latest/meta-data/iam/
file:///etc/passwd
https://portal.example.com/old -> https://portal.example.com/mid
https://portal.example.com/mid -> https://portal.example.com/new
https://portal.example.com/new -> https://portal.example.com/final
https://portal.example.com/final -> http://portal.example.com/downgrade
https://portal.example.com/loopA -> https://portal.example.com/loopB
https://portal.example.com/loopB -> https://portal.example.com/loopA
)";
  static constexpr const char* kTargetSitemap =
      R"(<urlset><url><loc>https://new.example.com/guide?a=1&amp;z=2</loc></url></urlset>)";

  std::vector<RawInputItem> legacy_items, target_items;
  std::vector<std::pair<std::string, std::string>> edges, unused_edges;
  ingest_input(kLegacyAndRedirects, legacy_items, edges);
  ingest_input(kTargetSitemap, target_items, unused_edges);

  CutoverConfig cfg;
  cfg.base_url = "https://portal.example.com/root/";
  auto rep = audit_domain_migration(legacy_items, edges, target_items, "", cfg);

  auto has = [&](const AuditReport& r, std::string_view id) {
    return std::ranges::any_of(r.findings, [&](const Finding& f) { return f.rule_id == id; });
  };
  for (const char* req : {"URL-002", "URL-003", "URL-004", "URL-006", "URL-007", "URL-008",
                          "HYG-001", "RED-001", "RED-002", "RED-003", "MIG-001"}) {
    if (!has(rep, req)) { fmt::print(stderr, "FAIL: missing {}\n", req); return 1; }
  }

  // Verify XML hreflang reciprocity + googlebot::RobotsMatcher conflict
  static constexpr const char* kXml =
      R"(<urlset><url><loc>https://example.com/private/en</loc><xhtml:link rel="alternate" hreflang="fr" href="https://example.com/private/fr"/></url></urlset>)";
  std::vector<RawInputItem> xitems;
  std::vector<std::pair<std::string, std::string>> xedges;
  ingest_input(kXml, xitems, xedges);
  auto xrep = audit_domain_migration(xitems, xedges, {}, "User-agent: *\nDisallow: /private/\n", cfg);
  if (!has(xrep, "SEO-001") || !has(xrep, "SEO-003")) {
    fmt::print(stderr, "FAIL: robots.txt or hreflang reciprocity audit failed\n");
    return 1;
  }

  render_report(rep);
  fmt::print("\nSELF-TEST PASSED (urlapi + noproxy CIDR + pugixml + libpsl + Boost.Graph SCC + Google robotstxt verified).\n");
  return 0;
}

}  // namespace migration_audit

int main(int argc, char** argv) {
  CLI::App app{"Pre-Cutover Domain-Migration SEO Sitemap, Redirect-Graph & URL Security Auditor"};
  migration_audit::CutoverConfig cfg;
  std::string input_file, target_sitemap, robots_file;
  bool json_out = false, self_test = false, keep_trackers = false;

  app.add_option("input", input_file, "Legacy XML sitemap, URL list, or redirect edges (stdin if omitted)");
  app.add_option("--target-sitemap,-t", target_sitemap, "Target-domain XML sitemap for cutover landing verification");
  app.add_option("--robots,-r", robots_file, "robots.txt file evaluated via googlebot::RobotsMatcher");
  app.add_option("--base,-b", cfg.base_url, "Base URL for relative resolution");
  app.add_option("--allow-host", cfg.allowed_hosts, "Allowed host allowlist (repeatable)");
  app.add_option("--max-hops", cfg.max_redirect_hops, "Max redirect chain hops");
  app.add_flag("--keep-trackers", keep_trackers);
  app.add_flag("--fail-on-high", cfg.fail_on_high);
  app.add_flag("--json,-j", json_out);
  app.add_flag("--self-test", self_test);
  auto* st = app.add_subcommand("selftest", "Run built-in verification suite");

  CLI11_PARSE(app, argc, argv);
  cfg.strip_trackers = !keep_trackers;
  if (self_test || st->parsed()) return migration_audit::run_self_test();

  auto slurp = [](const std::string& p) {
    std::ifstream f(p);
    return std::string((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
  };
  std::string in_txt = input_file.empty()
                           ? std::string((std::istreambuf_iterator<char>(std::cin)), std::istreambuf_iterator<char>())
                           : slurp(input_file);
  std::vector<migration_audit::RawInputItem> legacy_items, target_items;
  std::vector<std::pair<std::string, std::string>> edges, unused_edges;
  migration_audit::ingest_input(in_txt, legacy_items, edges);
  if (!target_sitemap.empty()) migration_audit::ingest_input(slurp(target_sitemap), target_items, unused_edges);
  std::string robots_txt = robots_file.empty() ? "" : slurp(robots_file);

  auto rep = migration_audit::audit_domain_migration(legacy_items, edges, target_items, robots_txt, cfg);
  if (json_out) {
    fmt::print("{}\n", nlohmann::json{{"total_urls", rep.urls.size()}, {"redirect_sccs", rep.redirect_sccs},
                                      {"cutover_traces", rep.cutover_traces}, {"findings", rep.findings}}.dump(2));
  } else {
    migration_audit::render_report(rep);
  }
  return (cfg.fail_on_high && std::ranges::any_of(rep.findings, [](const auto& f) {
            return f.severity == "HIGH" || f.severity == "CRITICAL";
          })) ? 1 : 0;
}
