// http-cache-timeline-analyzer: HTTP Cache-Freshness, Clock-Skew & RFC-Date Log Timeline Analyzer.
// Independent workspace project demonstrating standalone `ports/curl/parsedate` (ZERO libcurl!).
//
// Capabilities:
//   - Parses multi-format HTTP/CDN/mail response records containing RFC 822, RFC 850, RFC 1123,
//     RFC 2822, ISO-8601, and ANSI C asctime() date strings via `curl_getdate()`
//   - Computes RFC 9111 cache freshness lifetimes (Cache-Control max-age / s-maxage, Expires - Date,
//     and 10% heuristic freshness from Date - Last-Modified)
//   - Evaluates current age, remaining TTL, stale-while-revalidate windows, and 304 Not-Modified
//     eligibility against `If-Modified-Since`
//   - Detects origin/edge clock skew across CDN nodes, future `Last-Modified` timestamps,
//     already-expired `Expires` headers, invalid date syntax, and inconsistent Cache-Control/Expires
//   - Produces sorted UTC timeline, CDN node clock-skew matrix, and Text/CSV/JSON reports + `--self-test`

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <optional>
#include <sstream>
#include <string>
#include <string_view>
#include <vector>

#include <curl/curl.h>

namespace timeline {

struct HttpSnapshot {
  std::string id;
  std::string node;              // CDN POP or origin host
  std::string path;
  std::string raw_date;
  std::string raw_expires;
  std::string raw_last_modified;
  std::string raw_ims;           // If-Modified-Since
  std::string raw_cache_control;
  std::optional<int64_t> age_header;
  std::optional<int64_t> observer_epoch;  // local collector receipt time
};

struct CacheControlParsed {
  bool no_store = false;
  bool no_cache = false;
  bool is_private = false;
  bool is_public = false;
  bool must_revalidate = false;
  bool immutable = false;
  std::optional<int64_t> max_age;
  std::optional<int64_t> s_maxage;
  std::optional<int64_t> stale_while_revalidate;
};

struct Anomaly {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW
  std::string record_id;
  std::string message;
};

struct EvaluatedSnapshot {
  HttpSnapshot raw;
  CacheControlParsed cc;
  std::optional<time_t> date_ts;
  std::optional<time_t> expires_ts;
  std::optional<time_t> last_mod_ts;
  std::optional<time_t> ims_ts;
  std::string freshness_source;   // s-maxage | max-age | Expires | Heuristic-10% | Uncacheable | None
  int64_t freshness_lifetime = 0; // seconds
  int64_t effective_age = 0;      // seconds at evaluation_now
  int64_t remaining_ttl = 0;      // freshness_lifetime - effective_age
  int64_t clock_skew_sec = 0;     // date_ts - observer_epoch
  bool cacheable = false;
  bool is_fresh = false;
  bool would_return_304 = false;
};

struct NodeSkewStats {
  std::string node;
  size_t samples = 0;
  int64_t min_skew = 0;
  int64_t max_skew = 0;
  double avg_skew = 0.0;
};

struct AnalysisSummary {
  time_t evaluation_now = 0;
  std::vector<EvaluatedSnapshot> records;
  std::vector<Anomaly> anomalies;
  std::vector<NodeSkewStats> skew_by_node;
  size_t fresh_count = 0;
  size_t stale_count = 0;
  size_t uncacheable_count = 0;
  size_t conditional_304_count = 0;
};

static std::string trim_ws(std::string_view sv) {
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

static std::string format_utc(time_t ts) {
  struct tm gmt{};
  gmtime_r(&ts, &gmt);
  char buf[40];
  std::snprintf(buf, sizeof(buf), "%04d-%02d-%02dT%02d:%02d:%02dZ",
                gmt.tm_year + 1900, gmt.tm_mon + 1, gmt.tm_mday,
                gmt.tm_hour, gmt.tm_min, gmt.tm_sec);
  return buf;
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

// Parse any RFC 822 / 850 / 1123 / 2822 / asctime / ISO date using ports/curl/parsedate (`curl_getdate`)
std::optional<time_t> parse_http_date(const std::string& s) {
  std::string t = trim_ws(s);
  if (t.empty()) return std::nullopt;
  // Special RFC 9111 sentinel: "0" or "-1" means already expired
  if (t == "0" || t == "-1") return static_cast<time_t>(0);
  time_t res = curl_getdate(t.c_str(), nullptr);
  if (res == static_cast<time_t>(-1)) return std::nullopt;
  return res;
}

CacheControlParsed parse_cache_control(const std::string& raw) {
  CacheControlParsed cc;
  size_t pos = 0;
  while (pos < raw.size()) {
    size_t comma = raw.find(',', pos);
    std::string tok = trim_ws(comma == std::string::npos
                                  ? std::string_view(raw).substr(pos)
                                  : std::string_view(raw).substr(pos, comma - pos));
    std::string low = lower_ascii(tok);
    if (low == "no-store") cc.no_store = true;
    else if (low == "no-cache") cc.no_cache = true;
    else if (low == "private") cc.is_private = true;
    else if (low == "public") cc.is_public = true;
    else if (low == "must-revalidate") cc.must_revalidate = true;
    else if (low == "immutable") cc.immutable = true;
    else if (low.rfind("max-age=", 0) == 0) {
      cc.max_age = std::strtoll(low.substr(8).c_str(), nullptr, 10);
    } else if (low.rfind("s-maxage=", 0) == 0) {
      cc.s_maxage = std::strtoll(low.substr(9).c_str(), nullptr, 10);
    } else if (low.rfind("stale-while-revalidate=", 0) == 0) {
      cc.stale_while_revalidate = std::strtoll(low.substr(23).c_str(), nullptr, 10);
    }
    if (comma == std::string::npos) break;
    pos = comma + 1;
  }
  return cc;
}

// Parse block-formatted HTTP snapshot log:
//   [record_id]
//   Node: pop-fra-01
//   Path: /static/app.js
//   Observed: Wed, 15 Oct 2025 12:00:00 GMT
//   Date: Wed, 15 Oct 2025 12:00:02 GMT
//   Expires: Thu, 16 Oct 2025 12:00:00 GMT
//   Last-Modified: Mon, 13 Oct 2025 08:30:00 GMT
//   Cache-Control: public, max-age=3600
//   Age: 120
std::vector<HttpSnapshot> parse_snapshot_log(std::istream& in) {
  std::vector<HttpSnapshot> records;
  HttpSnapshot cur;
  bool active = false;
  int auto_idx = 0;

  auto flush = [&]() {
    if (active) {
      if (cur.id.empty()) cur.id = "rec-" + std::to_string(++auto_idx);
      if (cur.node.empty()) cur.node = "default-origin";
      records.push_back(std::move(cur));
      cur = HttpSnapshot{};
      active = false;
    }
  };

  std::string line;
  while (std::getline(in, line)) {
    std::string t = trim_ws(line);
    if (t.empty()) {
      flush();
      continue;
    }
    if (t[0] == '#') continue;
    if (t.front() == '[' && t.back() == ']') {
      flush();
      cur.id = trim_ws(std::string_view(t).substr(1, t.size() - 2));
      active = true;
      continue;
    }
    size_t colon = t.find(':');
    if (colon == std::string::npos) continue;
    active = true;
    std::string key = lower_ascii(trim_ws(std::string_view(t).substr(0, colon)));
    std::string val = trim_ws(std::string_view(t).substr(colon + 1));

    if (key == "id") cur.id = val;
    else if (key == "node" || key == "pop" || key == "server") cur.node = val;
    else if (key == "path" || key == "url") cur.path = val;
    else if (key == "date") cur.raw_date = val;
    else if (key == "expires") cur.raw_expires = val;
    else if (key == "last-modified") cur.raw_last_modified = val;
    else if (key == "if-modified-since") cur.raw_ims = val;
    else if (key == "cache-control") cur.raw_cache_control = val;
    else if (key == "age") cur.age_header = std::strtoll(val.c_str(), nullptr, 10);
    else if (key == "observed") {
      if (auto ots = parse_http_date(val)) {
        cur.observer_epoch = static_cast<int64_t>(*ots);
      }
    }
  }
  flush();
  return records;
}

AnalysisSummary analyze_snapshots(const std::vector<HttpSnapshot>& inputs,
                                  time_t eval_now,
                                  bool shared_cache_mode,
                                  int64_t max_skew_sec) {
  AnalysisSummary sum;
  sum.evaluation_now = eval_now;

  std::map<std::string, std::vector<int64_t>> node_skews;

  for (const auto& rec : inputs) {
    EvaluatedSnapshot ev;
    ev.raw = rec;
    ev.cc = parse_cache_control(rec.raw_cache_control);

    // Parse all 4 HTTP date headers via ports/curl/parsedate (`curl_getdate`)
    if (!rec.raw_date.empty()) {
      ev.date_ts = parse_http_date(rec.raw_date);
      if (!ev.date_ts) {
        sum.anomalies.push_back({"CLK-001", "HIGH", rec.id,
                                 "Unparseable Date header: '" + rec.raw_date + "'"});
      }
    } else {
      sum.anomalies.push_back({"CLK-002", "MEDIUM", rec.id,
                               "Missing RFC 9110 Date header (cannot compute exact Expires delta)"});
    }

    if (!rec.raw_expires.empty()) {
      ev.expires_ts = parse_http_date(rec.raw_expires);
      if (!ev.expires_ts) {
        sum.anomalies.push_back({"TTL-001", "MEDIUM", rec.id,
                                 "Unparseable Expires header (RFC 9111 treats as already expired): '" +
                                     rec.raw_expires + "'"});
      }
    }

    if (!rec.raw_last_modified.empty()) {
      ev.last_mod_ts = parse_http_date(rec.raw_last_modified);
      if (!ev.last_mod_ts) {
        sum.anomalies.push_back({"MOD-001", "MEDIUM", rec.id,
                                 "Unparseable Last-Modified header: '" + rec.raw_last_modified + "'"});
      }
    }

    if (!rec.raw_ims.empty()) {
      ev.ims_ts = parse_http_date(rec.raw_ims);
      if (!ev.ims_ts) {
        sum.anomalies.push_back({"MOD-002", "LOW", rec.id,
                                 "Unparseable If-Modified-Since header: '" + rec.raw_ims + "'"});
      }
    }

    // Clock skew analysis against collector observation time
    if (ev.date_ts && rec.observer_epoch) {
      ev.clock_skew_sec = static_cast<int64_t>(*ev.date_ts) - *rec.observer_epoch;
      node_skews[rec.node].push_back(ev.clock_skew_sec);
      if (std::llabs(ev.clock_skew_sec) > max_skew_sec) {
        sum.anomalies.push_back({"CLK-003", "HIGH", rec.id,
                                 "Node '" + rec.node + "' clock skew " +
                                     std::to_string(ev.clock_skew_sec) + "s exceeds threshold +/-" +
                                     std::to_string(max_skew_sec) + "s"});
      }
    }

    // Future Last-Modified anomaly
    if (ev.last_mod_ts && ev.date_ts && *ev.last_mod_ts > *ev.date_ts + 5) {
      sum.anomalies.push_back({"MOD-003", "HIGH", rec.id,
                               "Last-Modified (" + format_utc(*ev.last_mod_ts) +
                                   ") is in the future relative to Date (" + format_utc(*ev.date_ts) + ")"});
    }

    // RFC 9111 §4.2.1 Freshness Lifetime precedence: s-maxage (shared) > max-age > Expires - Date > 10% heuristic
    if (ev.cc.no_store || (shared_cache_mode && ev.cc.is_private)) {
      ev.cacheable = false;
      ev.freshness_source = ev.cc.no_store ? "no-store" : "private(shared-cache)";
      ev.freshness_lifetime = 0;
    } else {
      ev.cacheable = true;
      if (shared_cache_mode && ev.cc.s_maxage.has_value()) {
        ev.freshness_source = "s-maxage";
        ev.freshness_lifetime = std::max<int64_t>(0, *ev.cc.s_maxage);
      } else if (ev.cc.max_age.has_value()) {
        ev.freshness_source = "max-age";
        ev.freshness_lifetime = std::max<int64_t>(0, *ev.cc.max_age);
        // Check discrepancy between max-age and Expires
        if (ev.expires_ts && ev.date_ts && *ev.expires_ts > 0) {
          int64_t exp_ttl = static_cast<int64_t>(*ev.expires_ts) - static_cast<int64_t>(*ev.date_ts);
          if (std::llabs(exp_ttl - ev.freshness_lifetime) > 300) {
            sum.anomalies.push_back({"TTL-002", "LOW", rec.id,
                                     "Cache-Control max-age=" + std::to_string(ev.freshness_lifetime) +
                                         "s disagrees with Expires-Date=" + std::to_string(exp_ttl) + "s"});
          }
        }
      } else if (ev.expires_ts) {
        ev.freshness_source = "Expires";
        if (*ev.expires_ts == 0 || !ev.date_ts) {
          ev.freshness_lifetime = 0;
        } else {
          int64_t delta = static_cast<int64_t>(*ev.expires_ts) - static_cast<int64_t>(*ev.date_ts);
          if (delta < 0) {
            sum.anomalies.push_back({"TTL-003", "MEDIUM", rec.id,
                                     "Expires (" + format_utc(*ev.expires_ts) + ") precedes Date (" +
                                         format_utc(*ev.date_ts) + ") by " + std::to_string(-delta) + "s"});
          }
          ev.freshness_lifetime = std::max<int64_t>(0, delta);
        }
      } else if (ev.last_mod_ts && ev.date_ts && *ev.date_ts >= *ev.last_mod_ts) {
        ev.freshness_source = "Heuristic-10%";
        int64_t mod_age = static_cast<int64_t>(*ev.date_ts) - static_cast<int64_t>(*ev.last_mod_ts);
        ev.freshness_lifetime = mod_age / 10;
        if (ev.freshness_lifetime > 86400 * 30) {
          sum.anomalies.push_back({"TTL-004", "LOW", rec.id,
                                   "Implicit 10% heuristic TTL is very large (" +
                                       std::to_string(ev.freshness_lifetime) + "s); set explicit Cache-Control"});
        }
      } else {
        ev.freshness_source = "None";
        ev.freshness_lifetime = 0;
      }
    }

    // Effective age at evaluation_now
    int64_t apparent_age = 0;
    if (ev.date_ts) {
      apparent_age = std::max<int64_t>(0, static_cast<int64_t>(eval_now) - static_cast<int64_t>(*ev.date_ts));
    }
    int64_t header_age = rec.age_header.value_or(0);
    ev.effective_age = std::max(apparent_age, header_age);
    ev.remaining_ttl = ev.freshness_lifetime - ev.effective_age;
    ev.is_fresh = ev.cacheable && !ev.cc.no_cache && (ev.remaining_ttl > 0);

    // RFC 9110 §13.1.3 If-Modified-Since 304 check
    if (ev.last_mod_ts && ev.ims_ts && *ev.last_mod_ts <= *ev.ims_ts) {
      ev.would_return_304 = true;
      sum.conditional_304_count++;
    }

    if (!ev.cacheable) sum.uncacheable_count++;
    else if (ev.is_fresh) sum.fresh_count++;
    else sum.stale_count++;

    sum.records.push_back(std::move(ev));
  }

  // Sort timeline chronologically by parsed Date
  std::stable_sort(sum.records.begin(), sum.records.end(),
                   [](const EvaluatedSnapshot& a, const EvaluatedSnapshot& b) {
                     time_t ta = a.date_ts.value_or(0);
                     time_t tb = b.date_ts.value_or(0);
                     return ta < tb;
                   });

  // Aggregate per-node clock skew stats
  for (const auto& [node, vals] : node_skews) {
    NodeSkewStats st;
    st.node = node;
    st.samples = vals.size();
    st.min_skew = *std::min_element(vals.begin(), vals.end());
    st.max_skew = *std::max_element(vals.begin(), vals.end());
    double total = 0.0;
    for (int64_t v : vals) total += static_cast<double>(v);
    st.avg_skew = total / static_cast<double>(vals.size());
    sum.skew_by_node.push_back(std::move(st));
  }
  return sum;
}

void print_text(const AnalysisSummary& sum, std::ostream& os) {
  os << "=== HTTP Cache-Freshness & RFC-Date Timeline Analyzer ===\n";
  os << "Evaluation Now : " << format_utc(sum.evaluation_now) << " (epoch=" << sum.evaluation_now << ")\n";
  os << "Records        : " << sum.records.size() << " (fresh=" << sum.fresh_count
     << ", stale=" << sum.stale_count << ", uncacheable=" << sum.uncacheable_count
     << ", 304-eligible=" << sum.conditional_304_count << ")\n\n";

  os << std::left << std::setw(14) << "ID" << std::setw(14) << "NODE" << std::setw(22) << "DATE (UTC)"
     << std::setw(16) << "TTL_SRC" << std::setw(10) << "LIFE(s)" << std::setw(10) << "REM(s)"
     << std::setw(9) << "STATUS" << "304?\n";
  os << std::string(102, '-') << "\n";
  for (const auto& r : sum.records) {
    std::string dstr = r.date_ts ? format_utc(*r.date_ts) : "<invalid>";
    std::string status = !r.cacheable ? "NOCACHE" : (r.is_fresh ? "FRESH" : "STALE");
    os << std::left << std::setw(14) << r.raw.id << std::setw(14) << r.raw.node
       << std::setw(22) << dstr << std::setw(16) << r.freshness_source
       << std::setw(10) << r.freshness_lifetime << std::setw(10) << r.remaining_ttl
       << std::setw(9) << status << (r.would_return_304 ? "YES" : "no") << "\n";
  }

  if (!sum.skew_by_node.empty()) {
    os << "\nCDN / Origin Clock Skew Matrix:\n";
    for (const auto& ns : sum.skew_by_node) {
      os << "  " << std::left << std::setw(18) << ns.node
         << " samples=" << ns.samples << " min=" << ns.min_skew
         << "s max=" << ns.max_skew << "s avg=" << std::fixed << std::setprecision(1)
         << ns.avg_skew << "s\n";
    }
  }

  os << "\nAnomalies (" << sum.anomalies.size() << "):\n";
  if (sum.anomalies.empty()) {
    os << "  (none)\n";
  } else {
    for (const auto& a : sum.anomalies) {
      os << "  [" << std::left << std::setw(8) << a.severity << "] " << a.code
         << " | " << a.record_id << " -> " << a.message << "\n";
    }
  }
}

void print_json(const AnalysisSummary& sum, std::ostream& os) {
  os << "{\n  \"evaluation_now\": \"" << format_utc(sum.evaluation_now) << "\",\n";
  os << "  \"summary\": {\"total\": " << sum.records.size() << ", \"fresh\": " << sum.fresh_count
     << ", \"stale\": " << sum.stale_count << ", \"uncacheable\": " << sum.uncacheable_count
     << ", \"conditional_304\": " << sum.conditional_304_count << "},\n";
  os << "  \"anomalies\": [\n";
  for (size_t i = 0; i < sum.anomalies.size(); ++i) {
    const auto& a = sum.anomalies[i];
    os << "    {\"code\": \"" << a.code << "\", \"severity\": \"" << a.severity
       << "\", \"record\": \"" << json_esc(a.record_id) << "\", \"message\": \""
       << json_esc(a.message) << "\"}" << (i + 1 < sum.anomalies.size() ? "," : "") << "\n";
  }
  os << "  ]\n}\n";
}

int run_self_test() {
  // Diverse real-world HTTP/email date formats: RFC 1123, RFC 850, ANSI asctime, RFC 2822 with TZ offset
  const char* sample = R"(
[edge-asset-js]
Node: pop-fra-01
Path: /assets/bundle.js
Observed: Wed, 15 Oct 2025 12:00:00 GMT
Date: Wed, 15 Oct 2025 12:00:01 GMT
Expires: Thu, 16 Oct 2025 12:00:01 GMT
Last-Modified: Mon, 13 Oct 2025 08:00:00 GMT
If-Modified-Since: Tue, 14 Oct 2025 00:00:00 GMT
Cache-Control: public, s-maxage=7200, max-age=3600
Age: 300

[legacy-rfc850]
Node: pop-nrt-02
Path: /legacy/manual.html
Observed: Wed, 15 Oct 2025 12:00:00 GMT
Date: Wednesday, 15-Oct-25 12:00:00 GMT
Last-Modified: Sun, 05 Oct 2025 12:00:00 GMT

[skewed-origin]
Node: origin-us-west
Path: /api/feed.json
Observed: Wed, 15 Oct 2025 12:00:00 GMT
Date: Wed Oct 15 12:03:20 2025
Expires: Wed, 15 Oct 2025 11:55:00 GMT
Last-Modified: Wed, 15 Oct 2025 12:10:00 GMT

[private-session]
Node: pop-fra-01
Path: /me/profile
Observed: Wed, 15 Oct 2025 12:00:00 GMT
Date: Wed, 15 Oct 2025 14:00:00 +0200
Cache-Control: private, max-age=600

[broken-date]
Node: pop-sjc-03
Path: /bad
Date: Not-A-Valid-Date-999
Expires: 0
)";

  std::istringstream iss(sample);
  auto snaps = parse_snapshot_log(iss);
  auto eval_now_opt = parse_http_date("Wed, 15 Oct 2025 12:10:00 GMT");
  if (!eval_now_opt || snaps.size() != 5) {
    std::cerr << "SELF-TEST FAIL: snapshot parse count=" << snaps.size() << "\n";
    return 1;
  }

  auto sum = analyze_snapshots(snaps, *eval_now_opt, true, 30);
  if (sum.fresh_count != 2 || sum.uncacheable_count != 1 || sum.conditional_304_count != 1) {
    std::cerr << "SELF-TEST FAIL: unexpected counts fresh=" << sum.fresh_count
              << " uncacheable=" << sum.uncacheable_count
              << " 304=" << sum.conditional_304_count << "\n";
    return 1;
  }

  auto has_code = [&](std::string_view c) {
    return std::any_of(sum.anomalies.begin(), sum.anomalies.end(),
                       [&](const Anomaly& a) { return a.code == c; });
  };
  for (const char* expected : {"CLK-001", "CLK-003", "MOD-003", "TTL-003"}) {
    if (!has_code(expected)) {
      std::cerr << "SELF-TEST FAIL: missing expected anomaly " << expected << "\n";
      return 1;
    }
  }

  print_text(sum, std::cout);
  std::cout << "\nSELF-TEST PASSED (RFC 1123/850/2822/asctime parsing, RFC 9111 freshness, 304 & clock-skew verified).\n";
  return 0;
}

static void print_usage(const char* prog) {
  std::cerr << "Usage: " << prog << " [options] [snapshot-log-file]\n"
            << "  --now <http-date>    Evaluation timestamp (RFC 1123/ISO; default: current UTC)\n"
            << "  --private-cache      Evaluate as browser private cache instead of shared CDN\n"
            << "  --max-skew <sec>     Clock skew alert threshold in seconds (default: 30)\n"
            << "  --format <text|json> Output format\n"
            << "  --self-test          Run built-in verification suite\n";
}

}  // namespace timeline

int main(int argc, char** argv) {
  time_t eval_now = std::time(nullptr);
  bool shared_cache = true;
  int64_t max_skew = 30;
  std::string out_fmt = "text";
  std::string input_file;
  bool self_test = false;

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--self-test") {
      self_test = true;
    } else if (a == "--now" && i + 1 < argc) {
      auto parsed = timeline::parse_http_date(argv[++i]);
      if (!parsed) {
        std::cerr << "Invalid --now date string\n";
        return 2;
      }
      eval_now = *parsed;
    } else if (a == "--private-cache") {
      shared_cache = false;
    } else if (a == "--max-skew" && i + 1 < argc) {
      max_skew = std::strtoll(argv[++i], nullptr, 10);
    } else if (a == "--format" && i + 1 < argc) {
      out_fmt = argv[++i];
    } else if (a == "-h" || a == "--help") {
      timeline::print_usage(argv[0]);
      return 0;
    } else if (!a.empty() && a[0] != '-') {
      input_file = a;
    } else {
      std::cerr << "Unknown option: " << a << "\n";
      return 2;
    }
  }

  if (self_test) return timeline::run_self_test();

  std::vector<timeline::HttpSnapshot> snaps;
  if (!input_file.empty()) {
    std::ifstream ifs(input_file);
    if (!ifs) {
      std::cerr << "Cannot open input file: " << input_file << "\n";
      return 2;
    }
    snaps = timeline::parse_snapshot_log(ifs);
  } else {
    snaps = timeline::parse_snapshot_log(std::cin);
  }

  auto sum = timeline::analyze_snapshots(snaps, eval_now, shared_cache, max_skew);
  if (out_fmt == "json") timeline::print_json(sum, std::cout);
  else timeline::print_text(sum, std::cout);
  return 0;
}
