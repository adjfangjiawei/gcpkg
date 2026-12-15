// glob-artifact-classifier: Prioritized .gitignore & Release-Artifact Glob Rule Engine,
// Conflict/Shadowing Tracer, XXH64 Duplicate Detector & Footprint Classifier.
// Independent workspace project demonstrating standalone `ports/curl/fnmatch` (`Curl_fnmatch`, ZERO libcurl!),
// composing `ports/xxhash--cyan4973/xxh64`, `ports/cli11--cliutils`, `ports/nlohmann-json--nlohmann`,
// `ports/fmt--fmtlib/format`, and `ports/tabulate--p-ranav` (ZERO hand-rolled CLI/JSON/table/hash wheels!).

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
#include <vector>

#include <CLI/CLI.hpp>
#include <absl/strings/ascii.h>
#include <fmt/core.h>
#include <fmt/format.h>
#include <folly/String.h>
#include <nlohmann/json.hpp>
#include <tabulate/table.hpp>
#include <xxhash.h>

#include <curl_atom/fnmatch.h>

namespace glob_cls {

namespace fs = std::filesystem;
using json = nlohmann::json;

enum class RuleAction { Include, Exclude, Categorize };

struct GlobRule {
  int rule_index = 0;
  int line_number = 0;
  std::string raw_line;
  std::string pattern;         // normalized pattern passed to Curl_fnmatch
  RuleAction action = RuleAction::Categorize;
  std::string category;        // e.g. "binary", "debug-symbols", "headers", "docs", "ignored"
  bool match_basename_only = true;
  bool dir_only = false;
  bool syntax_valid = true;
  size_t hit_count = 0;
  size_t effective_wins = 0;
};

struct MatchTraceStep {
  int rule_index = 0;
  int line_number = 0;
  std::string pattern;
  std::string action;
  std::string category;
  bool matched = false;
};

struct FileEntry {
  std::string rel_path;
  std::string basename;
  uint64_t size_bytes = 0;
  bool is_dir = false;
  std::optional<uint64_t> xxh64;
};

struct ClassifiedArtifact {
  FileEntry file;
  bool included = true;
  std::string category = "uncategorized";
  int winning_rule_index = -1;
  std::string winning_pattern;
  std::vector<MatchTraceStep> trace;
};

struct RuleLintFinding {
  std::string code;
  std::string severity;  // HIGH | MEDIUM | LOW | INFO
  int line_number = 0;
  std::string pattern;
  std::string detail;
};

struct DuplicateGroup {
  uint64_t xxh64 = 0;
  uint64_t file_size = 0;
  std::vector<std::string> paths;
  uint64_t wasted_bytes = 0;
};

struct CategoryStats {
  std::string category;
  size_t file_count = 0;
  uint64_t total_bytes = 0;
  size_t excluded_count = 0;
};

struct ClassificationReport {
  std::string root_path;
  std::vector<GlobRule> rules;
  std::vector<ClassifiedArtifact> artifacts;
  std::map<std::string, CategoryStats> categories;
  std::vector<DuplicateGroup> duplicates;
  std::vector<RuleLintFinding> rule_findings;
  uint64_t total_bytes = 0;
  uint64_t included_bytes = 0;
  uint64_t excluded_bytes = 0;
  uint64_t duplicate_wasted_bytes = 0;
};

static std::string format_bytes(uint64_t b) {
  return folly::prettyPrint(static_cast<double>(b), folly::PRETTY_BYTES_IEC);
}

static const char* action_str(RuleAction a) {
  switch (a) {
    case RuleAction::Include: return "INCLUDE";
    case RuleAction::Exclude: return "EXCLUDE";
    case RuleAction::Categorize: return "CATEGORY";
  }
  return "UNKNOWN";
}

// ---------------------------------------------------------------------------
// Authoritative glob matching via standalone `ports/curl/fnmatch`
// ---------------------------------------------------------------------------
static int eval_curl_fnmatch(const std::string& pattern, const std::string& target) {
  return Curl_fnmatch(nullptr, pattern.c_str(), target.c_str());
}

// Match a rule against a relative path (handling path-anchored vs basename-only patterns
// and `**/` multi-segment prefix convenience via Curl_fnmatch)
static bool rule_matches_entry(const GlobRule& rule, const FileEntry& entry) {
  if (!rule.syntax_valid) return false;
  if (rule.dir_only && !entry.is_dir) return false;

  if (rule.match_basename_only) {
    return eval_curl_fnmatch(rule.pattern, entry.basename) == CURL_FNMATCH_MATCH;
  }

  // Path-qualified pattern: handle `**/` prefix by testing every path suffix boundary
  if (rule.pattern.starts_with("**/")) {
    const std::string sub = rule.pattern.substr(3);
    if (eval_curl_fnmatch(sub, entry.rel_path) == CURL_FNMATCH_MATCH) return true;
    size_t pos = 0;
    while ((pos = entry.rel_path.find('/', pos)) != std::string::npos) {
      ++pos;
      if (eval_curl_fnmatch(sub, entry.rel_path.substr(pos)) == CURL_FNMATCH_MATCH) return true;
    }
    return false;
  }

  return eval_curl_fnmatch(rule.pattern, entry.rel_path) == CURL_FNMATCH_MATCH;
}

// ---------------------------------------------------------------------------
// Rule File Parser (supports .gitignore syntax + `@category <name>: <pattern>`)
// ---------------------------------------------------------------------------
std::vector<GlobRule> parse_rules_stream(std::istream& is, std::vector<RuleLintFinding>& lint) {
  std::vector<GlobRule> rules;
  std::string line;
  int lineno = 0;
  int idx = 0;

  while (std::getline(is, line)) {
    ++lineno;
    if (!line.empty() && line.back() == '\r') line.pop_back();
    std::string trimmed(absl::StripAsciiWhitespace(line));
    if (trimmed.empty() || trimmed[0] == '#') continue;

    GlobRule r;
    r.rule_index = idx++;
    r.line_number = lineno;
    r.raw_line = trimmed;

    std::string pat;
    if (trimmed.starts_with("@category ")) {
      auto colon = trimmed.find(':');
      if (colon == std::string::npos) {
        lint.push_back({"SYN-001", "HIGH", lineno, trimmed,
                        "Malformed @category rule — expected '@category <name>: <glob>'"});
        continue;
      }
      r.action = RuleAction::Categorize;
      r.category = std::string(absl::StripAsciiWhitespace(std::string_view(trimmed).substr(10, colon - 10)));
      pat = std::string(absl::StripAsciiWhitespace(std::string_view(trimmed).substr(colon + 1)));
    } else if (trimmed[0] == '!') {
      r.action = RuleAction::Include;
      r.category = "re-included";
      pat = std::string(absl::StripAsciiWhitespace(std::string_view(trimmed).substr(1)));
    } else {
      r.action = RuleAction::Exclude;
      r.category = "excluded";
      pat = trimmed;
    }

    if (!pat.empty() && pat.back() == '/') {
      r.dir_only = true;
      pat.pop_back();
    }
    if (!pat.empty() && pat.front() == '/') {
      pat.erase(pat.begin());
      r.match_basename_only = false;
    } else {
      r.match_basename_only = (pat.find('/') == std::string::npos);
    }
    r.pattern = pat;

    // Validate pattern syntax using Curl_fnmatch directly (returns CURL_FNMATCH_FAIL on malformed `[...`)
    int probe_rc = eval_curl_fnmatch(r.pattern, "probe_syntax_check.txt");
    if (probe_rc == CURL_FNMATCH_FAIL) {
      r.syntax_valid = false;
      lint.push_back({"SYN-002", "HIGH", lineno, r.pattern,
                      "Curl_fnmatch returned CURL_FNMATCH_FAIL — malformed bracket/POSIX character class"});
    }
    rules.push_back(std::move(r));
  }
  return rules;
}

std::vector<GlobRule> default_release_rules(std::vector<RuleLintFinding>& lint) {
  static constexpr const char* kDefaultRules = R"RULES(
# Standard C/C++ release artifact classification & exclusion ruleset
@category binaries:     bin/*
@category shared-libs:  lib/*.so*
@category shared-libs:  lib/*.dylib
@category static-libs:  lib/*.a
@category headers:      include/*.[hH]
@category headers:      include/*.[hH][pPxX][pPxX]
@category pkg-metadata: **/*.pc
@category pkg-metadata: **/*Config.cmake
@category debug-syms:   *.dSYM
@category debug-syms:   *.pdb
@category debug-syms:   *.debug
@category docs:         share/doc/*
@category numbered-log: *.[[:digit:]][[:digit:]].log
# Exclude transient build leftovers unless explicitly re-included
*.o
*.tmp
*.swp
*_[[:xdigit:]][[:xdigit:]][[:xdigit:]][[:xdigit:]].bak
!bin/keep-me.tmp
)RULES";
  std::istringstream iss(kDefaultRules);
  return parse_rules_stream(iss, lint);
}

// ---------------------------------------------------------------------------
// Static Rule-Set Linter (duplicates, ineffective negations, shadowing)
// ---------------------------------------------------------------------------
static void lint_ruleset_post_eval(const std::vector<GlobRule>& rules,
                                   std::vector<RuleLintFinding>& lint) {
  std::unordered_map<std::string, int> seen_pat;
  for (const auto& r : rules) {
    std::string key = fmt::format("{}:{}", action_str(r.action), r.pattern);
    if (auto it = seen_pat.find(key); it != seen_pat.end()) {
      lint.push_back({"DUP-001", "MEDIUM", r.line_number, r.pattern,
                      fmt::format("Duplicate rule '{}' (first declared on line {})", r.pattern, it->second)});
    } else {
      seen_pat[key] = r.line_number;
    }

    if (r.syntax_valid && r.hit_count == 0) {
      lint.push_back({"DEAD-001", "INFO", r.line_number, r.pattern,
                      "Rule matched 0 files in scanned tree (potentially stale or over-specific)"});
    } else if (r.hit_count > 0 && r.effective_wins == 0) {
      lint.push_back({"SHAD-001", "MEDIUM", r.line_number, r.pattern,
                      fmt::format("Rule matched {} file(s) but was completely shadowed by later rules", r.hit_count)});
    }
  }
}

// ---------------------------------------------------------------------------
// Fast XXH64 file hashing via third-party `ports/xxhash--cyan4973/xxh64`
// ---------------------------------------------------------------------------
static std::optional<uint64_t> hash_file_xxh64(const fs::path& p) {
  std::ifstream ifs(p, std::ios::binary);
  if (!ifs) return std::nullopt;
  XXH64_state_t* st = XXH64_createState();
  if (!st) return std::nullopt;
  XXH64_reset(st, 0);
  char buf[16384];
  while (ifs.read(buf, sizeof(buf)) || ifs.gcount() > 0) {
    XXH64_update(st, buf, static_cast<size_t>(ifs.gcount()));
  }
  uint64_t digest = XXH64_digest(st);
  XXH64_freeState(st);
  return digest;
}

// ---------------------------------------------------------------------------
// Classification & Dedup Pipeline
// ---------------------------------------------------------------------------
ClassificationReport classify_entries(const std::string& root_label,
                                      std::vector<FileEntry> entries,
                                      std::vector<GlobRule> rules,
                                      std::vector<RuleLintFinding> initial_lint,
                                      bool keep_trace = false) {
  ClassificationReport rep;
  rep.root_path = root_label;
  rep.rules = std::move(rules);
  rep.rule_findings = std::move(initial_lint);

  std::unordered_map<uint64_t, std::vector<std::pair<std::string, uint64_t>>> by_hash;

  for (auto& fe : entries) {
    ClassifiedArtifact ca;
    ca.file = fe;
    ca.included = true;
    ca.category = "uncategorized";

    for (auto& r : rep.rules) {
      bool hit = rule_matches_entry(r, fe);
      if (keep_trace || hit) {
        if (keep_trace) {
          ca.trace.push_back({r.rule_index, r.line_number, r.pattern, action_str(r.action), r.category, hit});
        }
      }
      if (hit) {
        ++r.hit_count;
        if (r.action == RuleAction::Exclude) {
          ca.included = false;
          ca.category = "excluded";
          ca.winning_rule_index = r.rule_index;
          ca.winning_pattern = r.pattern;
        } else if (r.action == RuleAction::Include) {
          ca.included = true;
          if (ca.category == "excluded") ca.category = "re-included";
          ca.winning_rule_index = r.rule_index;
          ca.winning_pattern = r.pattern;
        } else {
          ca.category = r.category;
          ca.winning_rule_index = r.rule_index;
          ca.winning_pattern = r.pattern;
        }
      }
    }

    if (ca.winning_rule_index >= 0 && static_cast<size_t>(ca.winning_rule_index) < rep.rules.size()) {
      ++rep.rules[static_cast<size_t>(ca.winning_rule_index)].effective_wins;
    }

    rep.total_bytes += fe.size_bytes;
    if (ca.included) {
      rep.included_bytes += fe.size_bytes;
      if (fe.xxh64 && fe.size_bytes > 0) {
        by_hash[*fe.xxh64].push_back({fe.rel_path, fe.size_bytes});
      }
    } else {
      rep.excluded_bytes += fe.size_bytes;
    }

    auto& cs = rep.categories[ca.category];
    cs.category = ca.category;
    ++cs.file_count;
    cs.total_bytes += fe.size_bytes;
    if (!ca.included) ++cs.excluded_count;

    rep.artifacts.push_back(std::move(ca));
  }

  for (const auto& [h, vec] : by_hash) {
    if (vec.size() > 1) {
      DuplicateGroup dg;
      dg.xxh64 = h;
      dg.file_size = vec[0].second;
      for (const auto& [p, _] : vec) dg.paths.push_back(p);
      dg.wasted_bytes = dg.file_size * (vec.size() - 1);
      rep.duplicate_wasted_bytes += dg.wasted_bytes;
      rep.duplicates.push_back(std::move(dg));
    }
  }

  lint_ruleset_post_eval(rep.rules, rep.rule_findings);
  return rep;
}

std::vector<FileEntry> scan_filesystem_tree(const fs::path& root, bool compute_hashes) {
  std::vector<FileEntry> out;
  for (const auto& entry : fs::recursive_directory_iterator(root)) {
    if (!entry.is_regular_file()) continue;
    FileEntry fe;
    fe.rel_path = fs::relative(entry.path(), root).generic_string();
    fe.basename = entry.path().filename().string();
    std::error_code ec;
    fe.size_bytes = entry.file_size(ec);
    if (compute_hashes) fe.xxh64 = hash_file_xxh64(entry.path());
    out.push_back(std::move(fe));
  }
  std::sort(out.begin(), out.end(), [](const FileEntry& a, const FileEntry& b) {
    return a.rel_path < b.rel_path;
  });
  return out;
}

// ---------------------------------------------------------------------------
// Reporting via `tabulate` + `{fmt}` + `nlohmann::json`
// ---------------------------------------------------------------------------
void render_table_report(const ClassificationReport& rep) {
  fmt::print("=== Glob Artifact Classification & Dedup Report ===\n"
             "Root       : {}\n"
             "Artifacts  : {} file(s) | total={} | included={} | excluded={}\n"
             "Duplicates : {} group(s) wasting {}\n\n",
             rep.root_path, rep.artifacts.size(), format_bytes(rep.total_bytes),
             format_bytes(rep.included_bytes), format_bytes(rep.excluded_bytes),
             rep.duplicates.size(), format_bytes(rep.duplicate_wasted_bytes));

  tabulate::Table tbl;
  tbl.add_row({"CATEGORY", "FILES", "FOOTPRINT", "SHARE"});
  for (const auto& [name, st] : rep.categories) {
    double pct = rep.total_bytes > 0 ? (100.0 * static_cast<double>(st.total_bytes) / static_cast<double>(rep.total_bytes)) : 0.0;
    tbl.add_row({name, std::to_string(st.file_count), format_bytes(st.total_bytes), fmt::format("{:.1f}%", pct)});
  }
  std::cout << tbl << "\n\n";

  if (!rep.duplicates.empty()) {
    fmt::print("Duplicate Included Blobs (XXH64):\n");
    for (const auto& d : rep.duplicates) {
      fmt::print("  xxh64={:016x} size={} wasted={} -> {}\n",
                 d.xxh64, format_bytes(d.file_size), format_bytes(d.wasted_bytes),
                 fmt::join(d.paths, ", "));
    }
    fmt::print("\n");
  }

  fmt::print("Rule Lint Findings ({}):\n", rep.rule_findings.size());
  for (const auto& f : rep.rule_findings) {
    fmt::print("  [{:<6}] {} | line {} ('{}') -> {}\n",
               f.severity, f.code, f.line_number, f.pattern, f.detail);
  }
}

json report_to_json(const ClassificationReport& rep) {
  json cats = json::object();
  for (const auto& [name, st] : rep.categories) {
    cats[name] = {{"files", st.file_count}, {"bytes", st.total_bytes}, {"excluded", st.excluded_count}};
  }
  json dups = json::array();
  for (const auto& d : rep.duplicates) {
    dups.push_back({{"xxh64", fmt::format("{:016x}", d.xxh64)},
                    {"file_size", d.file_size},
                    {"wasted_bytes", d.wasted_bytes},
                    {"paths", d.paths}});
  }
  json fnds = json::array();
  for (const auto& f : rep.rule_findings) {
    fnds.push_back({{"code", f.code}, {"severity", f.severity},
                    {"line", f.line_number}, {"pattern", f.pattern}, {"detail", f.detail}});
  }
  return json{
      {"root", rep.root_path},
      {"total_files", rep.artifacts.size()},
      {"total_bytes", rep.total_bytes},
      {"included_bytes", rep.included_bytes},
      {"excluded_bytes", rep.excluded_bytes},
      {"duplicate_wasted_bytes", rep.duplicate_wasted_bytes},
      {"categories", std::move(cats)},
      {"duplicates", std::move(dups)},
      {"rule_findings", std::move(fnds)},
  };
}

// ---------------------------------------------------------------------------
// Self-Test (verifies Curl_fnmatch wildcards, POSIX classes, negation, shadowing & XXH64 dedup)
// ---------------------------------------------------------------------------
int run_self_test() {
  static constexpr const char* kRules = R"RULES(
@category binaries:     bin/*
@category shared-libs:  lib/*.so.[[:digit:]]*
@category headers:      include/*.[hH]
@category pkg-metadata: **/*.pc
@category numbered-log: *.[[:digit:]][[:digit:]].log
*.tmp
*.o
!bin/keep-me.tmp
[unclosed-bracket-syntax-error
@category binaries:     bin/*
)RULES";

  std::vector<RuleLintFinding> lint;
  std::istringstream iss(kRules);
  auto rules = parse_rules_stream(iss, lint);

  const uint64_t dup_hash = XXH64("identical-release-payload", 25, 0);
  const uint64_t uniq_hash = XXH64("unique-binary-payload", 21, 0);
  std::vector<FileEntry> synthetic = {
      {"bin/myserver",          "myserver",          524288, false, uniq_hash},
      {"bin/keep-me.tmp",       "keep-me.tmp",       4096,   false, dup_hash},
      {"lib/libcore.so.4.8",    "libcore.so.4.8",    131072, false, dup_hash},
      {"include/core.h",        "core.h",            8192,   false, XXH64("hdr", 3, 0)},
      {"lib/pkgconfig/core.pc", "core.pc",           512,    false, XXH64("pc", 2, 0)},
      {"logs/server.42.log",    "server.42.log",     65536,  false, XXH64("log", 3, 0)},
      {"build/temp.o",          "temp.o",            98304,  false, XXH64("obj", 3, 0)},
      {"build/scratch.tmp",     "scratch.tmp",       2048,   false, XXH64("tmp", 3, 0)},
  };

  auto rep = classify_entries("<synthetic-release-tree>", synthetic, rules, lint, true);
  render_table_report(rep);

  auto find_art = [&](std::string_view rel) -> const ClassifiedArtifact* {
    for (const auto& a : rep.artifacts) if (a.file.rel_path == rel) return &a;
    return nullptr;
  };
  auto has_lint = [&](std::string_view code) {
    return std::any_of(rep.rule_findings.begin(), rep.rule_findings.end(),
                       [&](const RuleLintFinding& f) { return f.code == code; });
  };

  if (!find_art("lib/libcore.so.4.8") || find_art("lib/libcore.so.4.8")->category != "shared-libs") {
    fmt::print(stderr, "FAIL: POSIX [[:digit:]] glob failed on libcore.so.4.8\n"); return 1;
  }
  if (!find_art("logs/server.42.log") || find_art("logs/server.42.log")->category != "numbered-log") {
    fmt::print(stderr, "FAIL: POSIX [[:digit:]][[:digit:]] glob failed on server.42.log\n"); return 1;
  }
  if (!find_art("bin/keep-me.tmp") || !find_art("bin/keep-me.tmp")->included) {
    fmt::print(stderr, "FAIL: negation rule !bin/keep-me.tmp failed\n"); return 1;
  }
  if (!find_art("build/scratch.tmp") || find_art("build/scratch.tmp")->included) {
    fmt::print(stderr, "FAIL: exclusion rule *.tmp failed\n"); return 1;
  }
  if (!has_lint("SYN-002") || !has_lint("DUP-001") || !has_lint("SHAD-001")) {
    fmt::print(stderr, "FAIL: expected SYN-002, DUP-001 & SHAD-001 rule lint findings\n"); return 1;
  }
  if (rep.duplicates.size() != 1 || rep.duplicates[0].wasted_bytes != 4096) {
    fmt::print(stderr, "FAIL: XXH64 duplicate artifact detection failed\n"); return 1;
  }

  fmt::print("\nSELF-TEST PASSED (Curl_fnmatch POSIX classes, negation, rule shadowing/syntax lint & XXH64 dedup verified).\n");
  return 0;
}

}  // namespace glob_cls

int main(int argc, char** argv) {
  CLI::App app{"Prioritized .gitignore & Release-Artifact Glob Classifier, Conflict Tracer & Dedup Analyzer"};
  app.require_subcommand(0, 1);

  bool self_test_flag = false;
  app.add_flag("--self-test", self_test_flag, "Run built-in verification suite");

  // Subcommand: classify
  auto* cls_cmd = app.add_subcommand("classify", "Walk a directory tree, classify artifacts & detect duplicates");
  std::string root_dir, rules_file;
  bool json_out = false, no_hash = false;
  cls_cmd->add_option("directory", root_dir, "Root directory to classify")->required();
  cls_cmd->add_option("--rules,-r", rules_file, "Path to rules/.gitignore file (defaults to built-in C/C++ release rules)");
  cls_cmd->add_flag("--json,-j", json_out, "Output JSON report");
  cls_cmd->add_flag("--no-hash", no_hash, "Skip XXH64 duplicate content hashing");

  // Subcommand: trace
  auto* trace_cmd = app.add_subcommand("trace", "Explain step-by-step which glob rules match a single relative path");
  std::string trace_path, trace_rules;
  trace_cmd->add_option("path", trace_path, "Relative path to trace")->required();
  trace_cmd->add_option("--rules,-r", trace_rules, "Path to rules file");

  // Subcommand: selftest
  auto* selftest_cmd = app.add_subcommand("selftest", "Run built-in verification suite");

  CLI11_PARSE(app, argc, argv);

  if (self_test_flag || selftest_cmd->parsed()) {
    return glob_cls::run_self_test();
  }

  auto load_rules = [](const std::string& path, std::vector<glob_cls::RuleLintFinding>& lint) {
    if (path.empty()) return glob_cls::default_release_rules(lint);
    std::ifstream ifs(path);
    if (!ifs) throw CLI::ValidationError("--rules", fmt::format("cannot open '{}'", path));
    return glob_cls::parse_rules_stream(ifs, lint);
  };

  if (trace_cmd->parsed()) {
    std::vector<glob_cls::RuleLintFinding> lint;
    auto rules = load_rules(trace_rules, lint);
    glob_cls::FileEntry fe;
    fe.rel_path = trace_path;
    fe.basename = std::filesystem::path(trace_path).filename().string();
    auto rep = glob_cls::classify_entries("<trace>", {fe}, std::move(rules), std::move(lint), true);
    const auto& a = rep.artifacts.front();
    fmt::print("Path     : {}\nDecision : {} (category='{}', winner='{}')\n\nRule Trace:\n",
               a.file.rel_path, a.included ? "INCLUDE" : "EXCLUDE", a.category, a.winning_pattern);
    for (const auto& s : a.trace) {
      fmt::print("  line {:<4} {:<8} {:<10} {:<24} -> {}\n",
                 s.line_number, s.matched ? "MATCH" : "skip", s.action, s.pattern, s.category);
    }
    return 0;
  }

  if (cls_cmd->parsed()) {
    std::vector<glob_cls::RuleLintFinding> lint;
    auto rules = load_rules(rules_file, lint);
    auto entries = glob_cls::scan_filesystem_tree(root_dir, !no_hash);
    auto rep = glob_cls::classify_entries(root_dir, std::move(entries), std::move(rules), std::move(lint), false);
    if (json_out) fmt::print("{}\n", glob_cls::report_to_json(rep).dump(2));
    else glob_cls::render_table_report(rep);
    return 0;
  }

  fmt::print("{}", app.help());
  return 0;
}
