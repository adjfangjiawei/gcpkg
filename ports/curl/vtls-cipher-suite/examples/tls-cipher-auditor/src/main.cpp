// tls-cipher-auditor: TLS Cipher Suite Policy Grader, OpenSSL<->IANA Translator & Config Hardener.
// Independent workspace project demonstrating standalone `ports/curl/vtls-cipher-suite` (ZERO libcurl!).
//
// Capabilities:
//   - Extracts cipher lists from raw colon/comma strings OR Nginx (`ssl_ciphers`), HAProxy
//     (`ssl-default-bind-ciphers`), and Apache (`SSLCipherSuite`) configuration files
//   - Walks and resolves every suite via `Curl_cipher_suite_walk_str` / `Curl_cipher_suite_lookup_id`
//   - Translates bidirectionally between OpenSSL names and RFC/IANA names via `Curl_cipher_suite_get_str`
//   - Classifies every suite on 6 crypto dimensions (TLS version, KEX, Auth, Bulk Cipher, MAC, AEAD/FS)
//   - Grades configurations (A+ / A / B / C / F) against Mozilla Modern, Mozilla Intermediate, and
//     NIST SP 800-52 Rev.2 profiles; detects preference-ordering bugs (CBC before AEAD, weak before strong)
//   - Synthesizes hardened replacement configs in Nginx, HAProxy, or OpenSSL formats + JSON/Text reports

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
#include <unordered_set>
#include <vector>

#include <curl_atom/cipher_suite.h>

namespace tls_audit {

enum class PolicyProfile { MozillaModern, MozillaIntermediate, NistSp80052 };

enum class SuiteTier { Recommended = 4, Acceptable = 3, LegacyWeak = 2, Insecure = 1, Unknown = 0 };

struct SuiteInfo {
  std::string raw_token;
  uint16_t iana_id = 0;
  std::string rfc_name;
  std::string openssl_name;
  std::string tls_version;   // "TLS 1.3" | "TLS 1.2" | "Legacy"
  std::string kex;           // "TLS1.3-ECDHE" | "ECDHE" | "DHE" | "RSA" | "PSK" | "OTHER"
  std::string auth;          // "Implicit" | "ECDSA" | "RSA" | "PSK" | "ANON"
  std::string bulk_cipher;   // "AES-256-GCM" | "AES-128-GCM" | "CHACHA20-POLY1305" | "AES-CBC" | "3DES" | "RC4" | "NULL"
  std::string mac;           // "AEAD-SHA384" | "AEAD-SHA256" | "SHA384" | "SHA256" | "SHA1" | "MD5"
  int key_bits = 0;
  bool forward_secrecy = false;
  bool aead = false;
  bool recognized = false;
  SuiteTier tier = SuiteTier::Unknown;
  std::vector<std::string> notes;
};

struct PolicyViolation {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW
  std::string suite;
  std::string message;
};

struct ConfigAuditResult {
  std::string source_label;
  std::string raw_cipher_spec;
  PolicyProfile profile = PolicyProfile::MozillaIntermediate;
  std::vector<SuiteInfo> suites;
  std::vector<PolicyViolation> violations;
  std::string grade = "F";
  int score = 0;
  std::vector<SuiteInfo> hardened_suites;
};

static std::string to_upper_ascii(std::string_view sv) {
  std::string out;
  out.reserve(sv.size());
  for (unsigned char c : sv) out.push_back(static_cast<char>(std::toupper(c)));
  return out;
}

static std::string trim_str(std::string_view sv) {
  size_t b = 0;
  while (b < sv.size() && std::isspace(static_cast<unsigned char>(sv[b]))) ++b;
  size_t e = sv.size();
  while (e > b && std::isspace(static_cast<unsigned char>(sv[e - 1]))) --e;
  return std::string(sv.substr(b, e - b));
}

static std::string hex_id(uint16_t id) {
  char buf[16];
  std::snprintf(buf, sizeof(buf), "0x%04X", static_cast<unsigned int>(id));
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

static std::string profile_name(PolicyProfile p) {
  switch (p) {
    case PolicyProfile::MozillaModern: return "mozilla-modern";
    case PolicyProfile::MozillaIntermediate: return "mozilla-intermediate";
    case PolicyProfile::NistSp80052: return "nist-sp800-52r2";
  }
  return "mozilla-intermediate";
}

static std::string tier_name(SuiteTier t) {
  switch (t) {
    case SuiteTier::Recommended: return "RECOMMENDED";
    case SuiteTier::Acceptable: return "ACCEPTABLE";
    case SuiteTier::LegacyWeak: return "LEGACY_WEAK";
    case SuiteTier::Insecure: return "INSECURE";
    case SuiteTier::Unknown: return "UNKNOWN";
  }
  return "UNKNOWN";
}

// Classify a single cipher suite using ports/curl/vtls-cipher-suite ID + RFC/OpenSSL names
SuiteInfo analyze_suite_token(std::string_view token) {
  SuiteInfo info;
  info.raw_token = std::string(token);
  if (token.empty()) return info;

  uint16_t id = Curl_cipher_suite_lookup_id(token.data(), token.size());
  if (id == 0) {
    // Also support explicit hex IANA IDs like 0x1302
    if (token.size() == 6 && (token.substr(0, 2) == "0x" || token.substr(0, 2) == "0X")) {
      char* endp = nullptr;
      unsigned long v = std::strtoul(std::string(token).c_str(), &endp, 16);
      if (endp && *endp == '\0' && v > 0 && v <= 0xFFFF) {
        char probe[96] = {0};
        if (Curl_cipher_suite_get_str(static_cast<uint16_t>(v), probe, sizeof(probe), true) == 0 && probe[0]) {
          id = static_cast<uint16_t>(v);
        }
      }
    }
  }

  if (id == 0) {
    info.recognized = false;
    info.tier = SuiteTier::Unknown;
    info.notes.push_back("Unrecognized cipher token (not in IANA/OpenSSL table)");
    return info;
  }

  info.recognized = true;
  info.iana_id = id;

  char rfc_buf[96] = {0};
  char ossl_buf[96] = {0};
  Curl_cipher_suite_get_str(id, rfc_buf, sizeof(rfc_buf), true);
  Curl_cipher_suite_get_str(id, ossl_buf, sizeof(ossl_buf), false);
  info.rfc_name = rfc_buf[0] ? rfc_buf : std::string(token);
  info.openssl_name = ossl_buf[0] ? ossl_buf : info.rfc_name;

  const std::string up = to_upper_ascii(info.rfc_name);

  // 1. TLS version & KEX/Auth classification
  if ((id & 0xFF00) == 0x1300) {
    info.tls_version = "TLS 1.3";
    info.kex = "TLS1.3-ECDHE";
    info.auth = "Implicit";
    info.forward_secrecy = true;
  } else {
    info.tls_version = "TLS 1.2";
    if (up.find("_ECDHE_") != std::string::npos) {
      info.kex = "ECDHE";
      info.forward_secrecy = true;
    } else if (up.find("_DHE_") != std::string::npos) {
      info.kex = "DHE";
      info.forward_secrecy = true;
    } else if (up.find("_PSK_") != std::string::npos) {
      info.kex = "PSK";
      info.forward_secrecy = false;
    } else if (up.find("TLS_RSA_") == 0) {
      info.kex = "RSA";
      info.forward_secrecy = false;
    } else {
      info.kex = "OTHER";
      info.forward_secrecy = false;
    }

    if (up.find("_ANON_") != std::string::npos) info.auth = "ANON";
    else if (up.find("_ECDSA_") != std::string::npos) info.auth = "ECDSA";
    else if (up.find("_RSA_") != std::string::npos || up.find("TLS_RSA_") == 0) info.auth = "RSA";
    else if (up.find("_PSK_") != std::string::npos) info.auth = "PSK";
    else info.auth = "OTHER";
  }

  // 2. Bulk cipher, key length & AEAD detection
  if (up.find("NULL") != std::string::npos) {
    info.bulk_cipher = "NULL";
    info.key_bits = 0;
  } else if (up.find("RC4") != std::string::npos) {
    info.bulk_cipher = "RC4";
    info.key_bits = 128;
  } else if (up.find("3DES") != std::string::npos || up.find("EDE_CBC") != std::string::npos) {
    info.bulk_cipher = "3DES-CBC";
    info.key_bits = 112;
  } else if (up.find("CHACHA20_POLY1305") != std::string::npos) {
    info.bulk_cipher = "CHACHA20-POLY1305";
    info.key_bits = 256;
    info.aead = true;
  } else if (up.find("AES_256_GCM") != std::string::npos) {
    info.bulk_cipher = "AES-256-GCM";
    info.key_bits = 256;
    info.aead = true;
  } else if (up.find("AES_128_GCM") != std::string::npos) {
    info.bulk_cipher = "AES-128-GCM";
    info.key_bits = 128;
    info.aead = true;
  } else if (up.find("AES_256_CCM") != std::string::npos) {
    info.bulk_cipher = "AES-256-CCM";
    info.key_bits = 256;
    info.aead = true;
  } else if (up.find("AES_128_CCM") != std::string::npos) {
    info.bulk_cipher = "AES-128-CCM";
    info.key_bits = 128;
    info.aead = true;
  } else if (up.find("AES_256_CBC") != std::string::npos) {
    info.bulk_cipher = "AES-256-CBC";
    info.key_bits = 256;
  } else if (up.find("AES_128_CBC") != std::string::npos) {
    info.bulk_cipher = "AES-128-CBC";
    info.key_bits = 128;
  } else if (up.find("ARIA") != std::string::npos) {
    info.bulk_cipher = (up.find("GCM") != std::string::npos) ? "ARIA-GCM" : "ARIA-CBC";
    info.key_bits = (up.find("256") != std::string::npos) ? 256 : 128;
    info.aead = (up.find("GCM") != std::string::npos);
  } else if (up.find("CAMELLIA") != std::string::npos) {
    info.bulk_cipher = (up.find("GCM") != std::string::npos) ? "CAMELLIA-GCM" : "CAMELLIA-CBC";
    info.key_bits = (up.find("256") != std::string::npos) ? 256 : 128;
    info.aead = (up.find("GCM") != std::string::npos);
  } else {
    info.bulk_cipher = "OTHER";
    info.key_bits = 128;
  }

  // 3. MAC / PRF hash
  if (up.ends_with("SHA384")) info.mac = info.aead ? "AEAD-SHA384" : "SHA384";
  else if (up.ends_with("SHA256")) info.mac = info.aead ? "AEAD-SHA256" : "SHA256";
  else if (up.ends_with("_SHA") || up.find("SHA1") != std::string::npos) info.mac = "SHA1";
  else if (up.find("MD5") != std::string::npos) info.mac = "MD5";
  else info.mac = info.aead ? "AEAD" : "UNKNOWN";

  // 4. Security tier scoring
  if (info.bulk_cipher == "NULL" || info.bulk_cipher == "RC4" || info.bulk_cipher == "3DES-CBC" ||
      info.auth == "ANON" || info.mac == "MD5") {
    info.tier = SuiteTier::Insecure;
    info.notes.push_back("Cryptographically broken primitive (" + info.bulk_cipher + "/" + info.auth + "/" + info.mac + ")");
  } else if (info.tls_version == "TLS 1.3" && info.aead) {
    info.tier = SuiteTier::Recommended;
  } else if (info.forward_secrecy && info.aead) {
    info.tier = SuiteTier::Recommended;
  } else if (info.forward_secrecy && !info.aead && info.mac != "SHA1") {
    info.tier = SuiteTier::Acceptable;
    info.notes.push_back("Non-AEAD CBC mode; prefer GCM/CHACHA20-POLY1305");
  } else {
    info.tier = SuiteTier::LegacyWeak;
    if (!info.forward_secrecy) info.notes.push_back("Lacks Forward Secrecy (static key exchange: " + info.kex + ")");
    if (!info.aead) info.notes.push_back("CBC mode vulnerable to padding-oracle class issues");
    if (info.mac == "SHA1") info.notes.push_back("Deprecated SHA-1 HMAC");
  }

  return info;
}

// Extract cipher tokens from a colon/comma/whitespace delimited list AND cross-verify
// with `Curl_cipher_suite_walk_str` from ports/curl/vtls-cipher-suite.
std::vector<SuiteInfo> parse_cipher_spec(const std::string& spec) {
  std::vector<SuiteInfo> out;

  // Walk raw tokens for exact positional reporting including unrecognized tokens
  size_t i = 0;
  while (i < spec.size()) {
    while (i < spec.size() && (spec[i] == ':' || spec[i] == ',' || spec[i] == ';' ||
                               std::isspace(static_cast<unsigned char>(spec[i])))) {
      ++i;
    }
    size_t start = i;
    while (i < spec.size() && spec[i] != ':' && spec[i] != ',' && spec[i] != ';' &&
           !std::isspace(static_cast<unsigned char>(spec[i]))) {
      ++i;
    }
    if (i > start) {
      std::string tok = spec.substr(start, i - start);
      // Skip OpenSSL exclusion/modifier operators like !aNULL, -SSLv3, @STRENGTH
      if (tok[0] == '!' || tok[0] == '-' || tok[0] == '@' || tok[0] == '+') {
        continue;
      }
      out.push_back(analyze_suite_token(tok));
    }
  }

  // Also cross-check recognized IDs via Curl_cipher_suite_walk_str!
  const char* cursor = spec.c_str();
  const char* end = spec.c_str() + spec.size();
  std::set<uint16_t> walked_ids;
  while (cursor < end) {
    const char* next_end = end;
    uint16_t wid = Curl_cipher_suite_walk_str(&cursor, &next_end);
    if (wid != 0) walked_ids.insert(wid);
    if (next_end <= cursor) break;
    cursor = next_end;
  }
  for (auto& s : out) {
    if (s.recognized && walked_ids.count(s.iana_id) == 0 && s.raw_token.rfind("0x", 0) != 0) {
      s.notes.push_back("Resolved via direct lookup_id (walk_str skipped delimiter variant)");
    }
  }
  return out;
}

// Parse Nginx / HAProxy / Apache config files to extract cipher directives automatically
std::vector<std::pair<std::string, std::string>> extract_directives_from_config(const std::string& text) {
  std::vector<std::pair<std::string, std::string>> found;
  std::istringstream iss(text);
  std::string line;
  int lineno = 0;
  while (std::getline(iss, line)) {
    ++lineno;
    std::string t = trim_str(line);
    if (t.empty() || t[0] == '#') continue;

    auto extract_after = [&](std::string_view key, const char* kind) -> bool {
      if (t.size() > key.size() && t.rfind(key, 0) == 0 &&
          std::isspace(static_cast<unsigned char>(t[key.size()]))) {
        std::string rest = trim_str(std::string_view(t).substr(key.size()));
        if (!rest.empty() && rest.back() == ';') rest.pop_back();
        rest = trim_str(rest);
        if (rest.size() >= 2 && ((rest.front() == '\'' && rest.back() == '\'') ||
                                 (rest.front() == '"' && rest.back() == '"'))) {
          rest = rest.substr(1, rest.size() - 2);
        }
        found.emplace_back(std::string(kind) + " (line " + std::to_string(lineno) + ")", rest);
        return true;
      }
      return false;
    };

    if (extract_after("ssl_ciphers", "nginx:ssl_ciphers")) continue;
    if (extract_after("ssl-default-bind-ciphers", "haproxy:bind-ciphers")) continue;
    if (extract_after("ssl-default-bind-ciphersuites", "haproxy:tls13-ciphersuites")) continue;
    if (extract_after("SSLCipherSuite", "apache:SSLCipherSuite")) continue;
  }
  return found;
}

ConfigAuditResult evaluate_policy(const std::string& label,
                                  const std::string& raw_spec,
                                  PolicyProfile profile) {
  ConfigAuditResult res;
  res.source_label = label;
  res.raw_cipher_spec = raw_spec;
  res.profile = profile;
  res.suites = parse_cipher_spec(raw_spec);

  int penalty = 0;
  bool has_tls13 = false;
  bool has_aead_fs = false;
  bool saw_non_aead = false;
  bool saw_128_before_256 = false;
  bool saw_128_aead = false;
  std::unordered_set<uint16_t> seen_ids;

  for (const auto& s : res.suites) {
    if (!s.recognized) {
      res.violations.push_back({"TLS-001", "HIGH", s.raw_token,
                                "Unrecognized cipher suite token (may be silently ignored or fail handshake)"});
      penalty += 15;
      continue;
    }

    if (!seen_ids.insert(s.iana_id).second) {
      res.violations.push_back({"TLS-002", "LOW", s.rfc_name,
                                "Duplicate cipher suite (" + hex_id(s.iana_id) + ") in preference list"});
      penalty += 2;
    }

    if (s.tls_version == "TLS 1.3") has_tls13 = true;
    if (s.aead && s.forward_secrecy) has_aead_fs = true;

    // Broken/insecure primitives
    if (s.tier == SuiteTier::Insecure) {
      res.violations.push_back({"TLS-003", "CRITICAL", s.rfc_name,
                                "Broken/insecure cipher suite (" + s.bulk_cipher + "/" + s.mac + ") must be removed"});
      penalty += 45;
    }

    // Profile-specific checks
    if (profile == PolicyProfile::MozillaModern) {
      if (s.tls_version != "TLS 1.3") {
        res.violations.push_back({"TLS-004", "HIGH", s.rfc_name,
                                  "Mozilla Modern profile permits TLS 1.3 suites only (got " + s.tls_version + ")"});
        penalty += 18;
      }
    } else if (profile == PolicyProfile::MozillaIntermediate) {
      if (!s.forward_secrecy) {
        res.violations.push_back({"TLS-005", "HIGH", s.rfc_name,
                                  "Mozilla Intermediate requires Forward Secrecy (ECDHE/DHE); got KEX=" + s.kex});
        penalty += 20;
      }
      if (!s.aead) {
        res.violations.push_back({"TLS-006", "MEDIUM", s.rfc_name,
                                  "Non-AEAD suite (" + s.bulk_cipher + ") discouraged by Mozilla Intermediate"});
        penalty += 12;
      }
    } else if (profile == PolicyProfile::NistSp80052) {
      if (s.bulk_cipher.find("AES") == std::string::npos) {
        res.violations.push_back({"TLS-007", "HIGH", s.rfc_name,
                                  "NIST SP 800-52 Rev.2 requires FIPS-approved AES cipher (got " + s.bulk_cipher + ")"});
        penalty += 20;
      }
      if (!s.forward_secrecy) {
        res.violations.push_back({"TLS-008", "HIGH", s.rfc_name,
                                  "NIST SP 800-52 Rev.2 requires ephemeral Forward Secrecy (ECDHE/DHE)"});
        penalty += 20;
      }
      if (s.mac == "SHA1" || s.mac == "MD5") {
        res.violations.push_back({"TLS-009", "CRITICAL", s.rfc_name,
                                  "NIST SP 800-52 Rev.2 forbids SHA-1/MD5 MAC (" + s.mac + ")"});
        penalty += 35;
      }
    }

    // Preference ordering checks
    if (!s.aead) {
      saw_non_aead = true;
    } else if (saw_non_aead) {
      res.violations.push_back({"TLS-010", "MEDIUM", s.rfc_name,
                                "AEAD suite placed AFTER non-AEAD CBC suite in server preference order"});
      penalty += 8;
    }
    if (s.aead && s.key_bits == 128) {
      saw_128_aead = true;
    } else if (s.aead && s.key_bits == 256 && saw_128_aead && !saw_128_before_256) {
      saw_128_before_256 = true;
      res.violations.push_back({"TLS-011", "LOW", s.rfc_name,
                                "256-bit AEAD suite ranked after 128-bit AEAD suite"});
      penalty += 3;
    }
  }

  if (res.suites.empty()) {
    res.violations.push_back({"TLS-012", "CRITICAL", "<empty>", "Empty cipher suite list"});
    penalty = 100;
  } else {
    if (!has_tls13 && profile != PolicyProfile::NistSp80052) {
      res.violations.push_back({"TLS-013", "MEDIUM", "<policy>",
                                "No TLS 1.3 cipher suites configured (missing 0x1301/0x1302/0x1303)"});
      penalty += 10;
    }
    if (!has_aead_fs) {
      res.violations.push_back({"TLS-014", "CRITICAL", "<policy>",
                                "No AEAD + Forward-Secrecy suite available"});
      penalty += 40;
    }
  }

  res.score = std::max(0, 100 - penalty);
  if (res.score >= 95 && res.violations.empty()) res.grade = "A+";
  else if (res.score >= 85) res.grade = "A";
  else if (res.score >= 70) res.grade = "B";
  else if (res.score >= 50) res.grade = "C";
  else res.grade = "F";

  // Synthesize hardened suite list for the requested profile
  std::vector<const char*> recommended_tokens;
  if (profile == PolicyProfile::MozillaModern) {
    recommended_tokens = {
        "TLS_AES_256_GCM_SHA384",
        "TLS_CHACHA20_POLY1305_SHA256",
        "TLS_AES_128_GCM_SHA256",
    };
  } else if (profile == PolicyProfile::NistSp80052) {
    recommended_tokens = {
        "TLS_AES_256_GCM_SHA384",
        "TLS_AES_128_GCM_SHA256",
        "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384",
        "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
        "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256",
        "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",
    };
  } else {
    recommended_tokens = {
        "TLS_AES_256_GCM_SHA384",
        "TLS_CHACHA20_POLY1305_SHA256",
        "TLS_AES_128_GCM_SHA256",
        "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384",
        "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
        "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256",
        "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256",
        "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256",
        "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",
    };
  }
  for (const char* tok : recommended_tokens) {
    SuiteInfo si = analyze_suite_token(tok);
    if (si.recognized) res.hardened_suites.push_back(std::move(si));
  }
  return res;
}

std::string render_hardened_snippet(const ConfigAuditResult& res, const std::string& target_fmt) {
  std::vector<std::string> tls13, tls12_ossl;
  for (const auto& s : res.hardened_suites) {
    if (s.tls_version == "TLS 1.3") tls13.push_back(s.rfc_name);
    else tls12_ossl.push_back(s.openssl_name);
  }
  auto join = [](const std::vector<std::string>& v, const char* sep) {
    std::string out;
    for (size_t i = 0; i < v.size(); ++i) {
      if (i) out += sep;
      out += v[i];
    }
    return out;
  };
  std::ostringstream os;
  if (target_fmt == "nginx") {
    os << "# Hardened Nginx TLS (" << profile_name(res.profile) << ")\n";
    os << "ssl_protocols " << (tls12_ossl.empty() ? "TLSv1.3" : "TLSv1.2 TLSv1.3") << ";\n";
    if (!tls12_ossl.empty()) os << "ssl_ciphers '" << join(tls12_ossl, ":") << "';\n";
    os << "ssl_prefer_server_ciphers off;\n";
  } else if (target_fmt == "haproxy") {
    os << "# Hardened HAProxy TLS (" << profile_name(res.profile) << ")\n";
    if (!tls12_ossl.empty()) os << "ssl-default-bind-ciphers " << join(tls12_ossl, ":") << "\n";
    if (!tls13.empty()) os << "ssl-default-bind-ciphersuites " << join(tls13, ":") << "\n";
  } else {
    std::vector<std::string> all_rfc;
    for (const auto& s : res.hardened_suites) all_rfc.push_back(s.rfc_name);
    os << join(all_rfc, ":") << "\n";
  }
  return os.str();
}

void print_audit_text(const ConfigAuditResult& res, const std::string& emit_fmt, std::ostream& os) {
  os << "=== TLS Cipher Suite Audit [" << res.source_label << "] ===\n";
  os << "Policy Profile : " << profile_name(res.profile) << "\n";
  os << "Grade / Score  : " << res.grade << " (" << res.score << "/100)\n";
  os << "Suites Parsed  : " << res.suites.size() << " | Violations: " << res.violations.size() << "\n\n";

  os << std::left << std::setw(8) << "IANA" << std::setw(10) << "VER" << std::setw(15) << "KEX"
     << std::setw(19) << "CIPHER" << std::setw(13) << "TIER" << "RFC / OPENSSL NAME\n";
  os << std::string(108, '-') << "\n";
  for (const auto& s : res.suites) {
    os << std::left << std::setw(8) << (s.recognized ? hex_id(s.iana_id) : "????")
       << std::setw(10) << (s.recognized ? s.tls_version : "-")
       << std::setw(15) << (s.recognized ? s.kex : "-")
       << std::setw(19) << (s.recognized ? s.bulk_cipher : "-")
       << std::setw(13) << tier_name(s.tier)
       << (s.recognized ? (s.rfc_name + "  [" + s.openssl_name + "]") : s.raw_token) << "\n";
  }

  os << "\nPolicy Violations:\n";
  if (res.violations.empty()) {
    os << "  (none — compliant with " << profile_name(res.profile) << ")\n";
  } else {
    for (const auto& v : res.violations) {
      os << "  [" << std::left << std::setw(8) << v.severity << "] " << v.code
         << " | " << v.suite << " -> " << v.message << "\n";
    }
  }
  if (!emit_fmt.empty()) {
    os << "\nRecommended Hardened Configuration:\n" << render_hardened_snippet(res, emit_fmt);
  }
}

void print_audit_json(const ConfigAuditResult& res, std::ostream& os) {
  os << "{\n";
  os << "  \"source\": \"" << json_esc(res.source_label) << "\",\n";
  os << "  \"profile\": \"" << profile_name(res.profile) << "\",\n";
  os << "  \"grade\": \"" << res.grade << "\",\n";
  os << "  \"score\": " << res.score << ",\n";
  os << "  \"suites\": [\n";
  for (size_t i = 0; i < res.suites.size(); ++i) {
    const auto& s = res.suites[i];
    os << "    {\"token\": \"" << json_esc(s.raw_token) << "\", \"recognized\": "
       << (s.recognized ? "true" : "false") << ", \"iana_id\": \"" << hex_id(s.iana_id)
       << "\", \"rfc_name\": \"" << json_esc(s.rfc_name) << "\", \"openssl_name\": \""
       << json_esc(s.openssl_name) << "\", \"tls_version\": \"" << s.tls_version
       << "\", \"aead\": " << (s.aead ? "true" : "false")
       << ", \"forward_secrecy\": " << (s.forward_secrecy ? "true" : "false")
       << ", \"tier\": \"" << tier_name(s.tier) << "\"}"
       << (i + 1 < res.suites.size() ? "," : "") << "\n";
  }
  os << "  ],\n";
  os << "  \"violations\": [\n";
  for (size_t i = 0; i < res.violations.size(); ++i) {
    const auto& v = res.violations[i];
    os << "    {\"code\": \"" << v.code << "\", \"severity\": \"" << v.severity
       << "\", \"suite\": \"" << json_esc(v.suite) << "\", \"message\": \""
       << json_esc(v.message) << "\"}" << (i + 1 < res.violations.size() ? "," : "") << "\n";
  }
  os << "  ]\n}\n";
}

int run_self_test() {
  // 1. Audit a legacy Nginx config containing CBC-before-AEAD, non-FS RSA, unknown suite, and SHA-1
  const std::string legacy_nginx = R"(
# Legacy production edge config
ssl_ciphers 'AES128-SHA:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-RSA-AES256-GCM-SHA384:TLS_AES_256_GCM_SHA384:BOGUS_CIPHER_XYZ';
)";
  auto dirs = extract_directives_from_config(legacy_nginx);
  if (dirs.size() != 1) {
    std::cerr << "SELF-TEST FAIL: expected 1 nginx directive, got " << dirs.size() << "\n";
    return 1;
  }
  auto legacy_res = evaluate_policy(dirs[0].first, dirs[0].second, PolicyProfile::MozillaIntermediate);
  auto has_code = [&](const ConfigAuditResult& r, std::string_view c) {
    return std::any_of(r.violations.begin(), r.violations.end(),
                       [&](const PolicyViolation& v) { return v.code == c; });
  };
  for (const char* expected : {"TLS-001", "TLS-005", "TLS-006", "TLS-010", "TLS-011"}) {
    if (!has_code(legacy_res, expected)) {
      std::cerr << "SELF-TEST FAIL: legacy audit missing expected violation " << expected << "\n";
      return 1;
    }
  }
  if (legacy_res.grade == "A+" || legacy_res.grade == "A") {
    std::cerr << "SELF-TEST FAIL: legacy config unexpectedly scored " << legacy_res.grade << "\n";
    return 1;
  }

  // 2. Verify Mozilla Modern A+ pass on TLS 1.3 AEAD suites
  const std::string modern_spec = "TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256";
  auto modern_res = evaluate_policy("modern-test", modern_spec, PolicyProfile::MozillaModern);
  if (modern_res.grade != "A+" || !modern_res.violations.empty()) {
    std::cerr << "SELF-TEST FAIL: modern TLS 1.3 spec got grade=" << modern_res.grade << "\n";
    return 1;
  }

  // 3. Verify NIST SP 800-52 flags ChaCha20 as non-FIPS-AES while passing AES-GCM
  auto nist_res = evaluate_policy("nist-test", modern_spec, PolicyProfile::NistSp80052);
  if (!has_code(nist_res, "TLS-007")) {
    std::cerr << "SELF-TEST FAIL: NIST profile failed to flag ChaCha20\n";
    return 1;
  }

  // 4. Bidirectional OpenSSL <-> RFC translation sanity check via ports/curl/vtls-cipher-suite
  SuiteInfo tr = analyze_suite_token("ECDHE-RSA-AES256-GCM-SHA384");
  if (!tr.recognized || tr.iana_id != 0xC030 ||
      tr.rfc_name != "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384") {
    std::cerr << "SELF-TEST FAIL: OpenSSL->RFC translation mismatch: " << tr.rfc_name << "\n";
    return 1;
  }

  print_audit_text(legacy_res, "nginx", std::cout);
  std::cout << "\nSELF-TEST PASSED (Nginx extraction, OpenSSL<->IANA translation, Modern/Intermediate/NIST profiles verified).\n";
  return 0;
}

static void print_usage(const char* prog) {
  std::cerr << "Usage: " << prog << " [options] [cipher-string | --file <config>]\n"
            << "  --profile <name>   mozilla-modern | mozilla-intermediate | nist-sp800-52r2\n"
            << "  --file <path>      Parse Nginx/HAProxy/Apache config file\n"
            << "  --emit <fmt>       Emit hardened snippet: nginx | haproxy | rfc\n"
            << "  --format <fmt>     Output format: text | json\n"
            << "  --self-test        Run built-in verification suite\n";
}

}  // namespace tls_audit

int main(int argc, char** argv) {
  tls_audit::PolicyProfile profile = tls_audit::PolicyProfile::MozillaIntermediate;
  std::string file_path;
  std::string cipher_arg;
  std::string emit_fmt = "nginx";
  std::string out_fmt = "text";
  bool self_test = false;

  for (int i = 1; i < argc; ++i) {
    std::string a = argv[i];
    if (a == "--self-test") {
      self_test = true;
    } else if (a == "--profile" && i + 1 < argc) {
      std::string p = argv[++i];
      if (p == "mozilla-modern" || p == "modern") profile = tls_audit::PolicyProfile::MozillaModern;
      else if (p == "nist" || p == "nist-sp800-52r2") profile = tls_audit::PolicyProfile::NistSp80052;
      else profile = tls_audit::PolicyProfile::MozillaIntermediate;
    } else if (a == "--file" && i + 1 < argc) {
      file_path = argv[++i];
    } else if (a == "--emit" && i + 1 < argc) {
      emit_fmt = argv[++i];
    } else if (a == "--format" && i + 1 < argc) {
      out_fmt = argv[++i];
    } else if (a == "-h" || a == "--help") {
      tls_audit::print_usage(argv[0]);
      return 0;
    } else if (!a.empty() && a[0] != '-') {
      cipher_arg = a;
    } else {
      std::cerr << "Unknown option: " << a << "\n";
      return 2;
    }
  }

  if (self_test) return tls_audit::run_self_test();

  if (!file_path.empty()) {
    std::ifstream ifs(file_path);
    if (!ifs) {
      std::cerr << "Cannot open config file: " << file_path << "\n";
      return 2;
    }
    std::ostringstream ss;
    ss << ifs.rdbuf();
    auto directives = tls_audit::extract_directives_from_config(ss.str());
    if (directives.empty()) {
      auto res = tls_audit::evaluate_policy(file_path, tls_audit::trim_str(ss.str()), profile);
      if (out_fmt == "json") tls_audit::print_audit_json(res, std::cout);
      else tls_audit::print_audit_text(res, emit_fmt, std::cout);
      return (res.grade == "F") ? 1 : 0;
    }
    int worst_rc = 0;
    for (const auto& [lbl, spec] : directives) {
      auto res = tls_audit::evaluate_policy(file_path + ":" + lbl, spec, profile);
      if (out_fmt == "json") tls_audit::print_audit_json(res, std::cout);
      else tls_audit::print_audit_text(res, emit_fmt, std::cout);
      if (res.grade == "F") worst_rc = 1;
    }
    return worst_rc;
  }

  if (cipher_arg.empty()) {
    std::ostringstream ss;
    ss << std::cin.rdbuf();
    cipher_arg = tls_audit::trim_str(ss.str());
  }
  auto res = tls_audit::evaluate_policy("cli-input", cipher_arg, profile);
  if (out_fmt == "json") tls_audit::print_audit_json(res, std::cout);
  else tls_audit::print_audit_text(res, emit_fmt, std::cout);
  return (res.grade == "F") ? 1 : 0;
}
