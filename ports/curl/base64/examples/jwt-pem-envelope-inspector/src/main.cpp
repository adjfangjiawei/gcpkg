// jwt-pem-envelope-inspector: Zero-Trust RFC 8705 mTLS-Bound JWT, PEM Chain & data: URI Policy Gate.
// Independent workspace project demonstrating standalone `ports/curl/base64` (ZERO libcurl!).
//
// ZERO solved-library wheel reinvention — every generic algorithm is delegated to a dedicated port:
//   - Base64 & Base64URL codec            -> `ports/curl/base64` (`curlx_base64_{encode,url_encode,decode}`)
//   - HMAC-SHA256 & SHA-256 thumbprints   -> `ports/curl/crypto-hmac` + `ports/curl/crypto-sha256`
//   - X.509 / PKCS#8 DER & key inspection -> `ports/openssl/crypto` (`d2i_X509`, `EVP_PKEY`, `OBJ_nid2sn`)
//   - Payload MIME magic detection        -> `ports/file--file` (`libmagic`: `magic_buffer`)
//   - Constant-time signature compare     -> `ports/libsodium--jedisct1` (`sodium_memcmp`)
//   - Policy manifest / regex / time      -> `yaml-cpp`, `re2`, `abseil/time`, `abseil/strings`
//   - CLI / JSON / Format / Table         -> `CLI11`, `nlohmann::json`, `{fmt}`, `tabulate`
//
// Unique composite application problem solved:
//   Enforces a unified Zero-Trust API-Gateway pre-admission gate over an entire request auth bundle:
//   (1) Decodes Bearer JWT & verifies HS256 + RFC 7519 claims + PII leakage redaction;
//   (2) Decodes mTLS PEM client-certificate chain via OpenSSL and computes RFC 8705 SHA-256 Base64URL
//       certificate thumbprint (`x5t#S256`), verifying cryptographic binding against JWT `cnf.x5t#S256`;
//   (3) Audits inline RFC 2397 `data:` URI attachments against org MIME allowlists & `libmagic` polyglot checks;
//   (4) Produces a correlated ALLOW / DENY admission verdict under a declarative YAML zero-trust policy.

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <memory>
#include <optional>
#include <ranges>
#include <span>
#include <string>
#include <string_view>
#include <unordered_set>
#include <vector>

#include <CLI/CLI.hpp>
#include <absl/strings/ascii.h>
#include <absl/strings/escaping.h>
#include <absl/strings/match.h>
#include <absl/strings/str_replace.h>
#include <absl/strings/str_split.h>
#include <absl/time/clock.h>
#include <absl/time/time.h>
#include <fmt/core.h>
#include <fmt/format.h>
#include <magic.h>
#include <nlohmann/json.hpp>
#include <openssl/evp.h>
#include <openssl/objects.h>
#include <openssl/x509.h>
#include <re2/re2.h>
#include <sodium.h>
#include <tabulate/table.hpp>
#include <yaml-cpp/yaml.h>

#include <curl_atom/base64.h>
#include <curl_atom/hmac.h>
#include <curl_atom/sha256.h>

namespace zt_gate {

using json = nlohmann::json;

struct PolicyViolation {
  std::string code;
  std::string severity;  // CRITICAL | HIGH | MEDIUM | LOW
  std::string layer;     // JWT | MTLS-PEM | RFC8705-BINDING | DATA-URI
  std::string detail;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(PolicyViolation, code, severity, layer, detail)

struct ZeroTrustPolicy {
  std::string policy_name = "default-zero-trust";
  std::string hs256_secret;
  std::string expected_issuer;
  std::string expected_audience;
  bool require_mtls_binding = true;   // Enforce RFC 8705 cnf.x5t#S256 == client cert thumbprint
  int min_rsa_bits = 2048;
  int min_ec_bits = 256;
  int64_t clock_skew_sec = 60;
  int64_t max_jwt_ttl_sec = 3600;
  size_t max_data_uri_bytes = 262144;
  std::unordered_set<std::string> allowed_data_mimes = {"image/png", "image/jpeg", "application/pdf", "text/plain"};
  std::unordered_set<std::string> forbidden_sig_algs = {"md5WithRSAEncryption", "sha1WithRSAEncryption", "ecdsa-with-SHA1"};
  std::unordered_set<std::string> forbidden_pii_claims = {"email", "phone", "ssn", "password", "api_key", "credit_card"};
  std::optional<absl::Time> now_override;
};

struct RequestEnvelope {
  std::string request_id;
  std::string bearer_jwt;
  std::string mtls_pem_chain;
  std::vector<std::string> inline_data_uris;
};

struct CertSummary {
  std::string pem_label;
  std::string subject;
  std::string issuer;
  std::string sig_alg;
  std::string key_type;
  int key_bits = 0;
  std::string x5t_s256_b64url;  // RFC 8705 Base64URL(SHA-256(DER))
  bool expired = false;
  bool not_yet_valid = false;
  bool is_private_key = false;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(CertSummary, pem_label, subject, issuer, sig_alg,
                                   key_type, key_bits, x5t_s256_b64url, expired, is_private_key)

struct DataUriSummary {
  std::string declared_mime;
  std::string sniffed_mime;
  size_t decoded_bytes = 0;
  std::string sha256_hex;
  bool allowed = false;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(DataUriSummary, declared_mime, sniffed_mime, decoded_bytes, sha256_hex, allowed)

struct AdmissionVerdict {
  std::string request_id;
  std::string decision = "ALLOW";  // ALLOW | DENY
  std::string jwt_alg;
  std::string jwt_sig_status = "UNVERIFIED";
  std::string jwt_cnf_x5t_s256;
  std::string leaf_cert_x5t_s256;
  bool rfc8705_bound = false;
  json redacted_jwt_claims = json::object();
  std::vector<CertSummary> pem_blocks;
  std::vector<DataUriSummary> attachments;
  std::vector<PolicyViolation> violations;
};
NLOHMANN_DEFINE_TYPE_NON_INTRUSIVE(AdmissionVerdict, request_id, decision, jwt_alg, jwt_sig_status,
                                   jwt_cnf_x5t_s256, leaf_cert_x5t_s256, rfc8705_bound,
                                   redacted_jwt_claims, pem_blocks, attachments, violations)

// ---------------------------------------------------------------------------
// Core Base64 / Base64URL Codec via Standalone `ports/curl/base64`
// ---------------------------------------------------------------------------
static std::optional<std::vector<uint8_t>> b64_decode_std(std::string_view encoded) {
  std::string compact;
  compact.reserve(encoded.size());
  std::ranges::copy_if(encoded, std::back_inserter(compact), [](unsigned char c) { return !std::isspace(c); });
  if (compact.empty()) return std::vector<uint8_t>{};
  unsigned char* raw = nullptr;
  size_t raw_len = 0;
  if (curlx_base64_decode(compact.c_str(), &raw, &raw_len) != CURLE_OK || !raw) return std::nullopt;
  std::vector<uint8_t> out(raw, raw + raw_len);
  std::free(raw);
  return out;
}

static std::optional<std::vector<uint8_t>> b64url_decode(std::string_view b64url) {
  if (b64url.size() % 4 == 1) return std::nullopt;
  std::string std_b64 = absl::StrReplaceAll(b64url, {{"-", "+"}, {"_", "/"}});
  std_b64.append((4 - (std_b64.size() % 4)) % 4, '=');
  return b64_decode_std(std_b64);
}

static std::string b64_encode_std(std::span<const uint8_t> data) {
  char* out = nullptr;
  size_t len = 0;
  if (curlx_base64_encode(reinterpret_cast<const char*>(data.data()), data.size(), &out, &len) != CURLE_OK || !out) {
    return {};
  }
  std::string s(out, len);
  std::free(out);
  return s;
}

static std::string b64url_encode(std::span<const uint8_t> data) {
  char* out = nullptr;
  size_t len = 0;
  if (curlx_base64url_encode(reinterpret_cast<const char*>(data.data()), data.size(), &out, &len) != CURLE_OK || !out) {
    return {};
  }
  std::string s(out, len);
  std::free(out);
  return s;
}

static std::array<uint8_t, 32> sha256_raw(std::span<const uint8_t> data) {
  std::array<uint8_t, 32> d{};
  Curl_sha256it(d.data(), data.data(), data.size());
  return d;
}

// RFC 8705 §3.1: Certificate SHA-256 Thumbprint = Base64URL(SHA-256(DER(cert)))
static std::string rfc8705_cert_thumbprint(std::span<const uint8_t> der_bytes) {
  return b64url_encode(sha256_raw(der_bytes));
}

// ---------------------------------------------------------------------------
// Policy Loader via `ports/yaml-cpp--jbeder`
// ---------------------------------------------------------------------------
ZeroTrustPolicy load_policy_yaml(const std::string& yaml_txt) {
  YAML::Node root = YAML::Load(yaml_txt);
  ZeroTrustPolicy p;
  if (root["policy_name"]) p.policy_name = root["policy_name"].as<std::string>();
  if (root["hs256_secret"]) p.hs256_secret = root["hs256_secret"].as<std::string>();
  if (root["expected_issuer"]) p.expected_issuer = root["expected_issuer"].as<std::string>();
  if (root["expected_audience"]) p.expected_audience = root["expected_audience"].as<std::string>();
  if (root["require_mtls_binding"]) p.require_mtls_binding = root["require_mtls_binding"].as<bool>();
  if (root["min_rsa_bits"]) p.min_rsa_bits = root["min_rsa_bits"].as<int>();
  if (root["min_ec_bits"]) p.min_ec_bits = root["min_ec_bits"].as<int>();
  if (root["max_jwt_ttl_sec"]) p.max_jwt_ttl_sec = root["max_jwt_ttl_sec"].as<int64_t>();
  if (root["max_data_uri_bytes"]) p.max_data_uri_bytes = root["max_data_uri_bytes"].as<size_t>();
  if (root["allowed_data_mimes"] && root["allowed_data_mimes"].IsSequence()) {
    p.allowed_data_mimes.clear();
    for (const auto& m : root["allowed_data_mimes"]) p.allowed_data_mimes.insert(absl::AsciiStrToLower(m.as<std::string>()));
  }
  return p;
}

// ---------------------------------------------------------------------------
// Layer 1: JWT Verification, Claim Policy & PII Redaction
// ---------------------------------------------------------------------------
static std::string sign_hs256_jwt(const json& hdr, const json& pay, std::string_view secret) {
  std::string hs = hdr.dump(), ps = pay.dump();
  std::string body = fmt::format("{}.{}",
                                 b64url_encode({reinterpret_cast<const uint8_t*>(hs.data()), hs.size()}),
                                 b64url_encode({reinterpret_cast<const uint8_t*>(ps.data()), ps.size()}));
  std::array<unsigned char, 32> mac{};
  Curl_hmacit(&Curl_HMAC_SHA256,
              reinterpret_cast<const unsigned char*>(secret.data()), secret.size(),
              reinterpret_cast<const unsigned char*>(body.data()), body.size(),
              mac.data());
  return fmt::format("{}.{}", body, b64url_encode(mac));
}

static void evaluate_jwt_layer(std::string_view raw_bearer,
                               const ZeroTrustPolicy& pol,
                               AdmissionVerdict& out) {
  std::string_view tok = absl::StripAsciiWhitespace(raw_bearer);
  if (absl::StartsWithIgnoreCase(tok, "Bearer ")) tok = absl::StripAsciiWhitespace(tok.substr(7));

  std::vector<std::string_view> segs = absl::StrSplit(tok, '.');
  if (segs.size() != 3) {
    out.violations.push_back({"JWT-FMT", "CRITICAL", "JWT",
                              fmt::format("Malformed JWS: expected 3 segments, got {}", segs.size())});
    return;
  }

  auto h_raw = b64url_decode(segs[0]);
  auto p_raw = b64url_decode(segs[1]);
  auto s_raw = b64url_decode(segs[2]);
  if (!h_raw || !p_raw || !s_raw) {
    out.violations.push_back({"JWT-B64", "CRITICAL", "JWT", "Invalid Base64URL encoding in JWS segment"});
    return;
  }

  json hdr, pay;
  try {
    hdr = json::parse(h_raw->begin(), h_raw->end());
    pay = json::parse(p_raw->begin(), p_raw->end());
  } catch (const std::exception& ex) {
    out.violations.push_back({"JWT-JSON", "CRITICAL", "JWT", fmt::format("JSON parse error: {}", ex.what())});
    return;
  }

  out.jwt_alg = hdr.value("alg", "");
  if (out.jwt_alg.empty() || absl::EqualsIgnoreCase(out.jwt_alg, "none")) {
    out.jwt_sig_status = "NONE_INSECURE";
    out.violations.push_back({"JWT-ALG-NONE", "CRITICAL", "JWT", "Unsigned alg=none token rejected"});
  }
  if (hdr.contains("jku") || hdr.contains("x5u") || hdr.contains("jwk")) {
    out.violations.push_back({"JWT-HDR-INJ", "HIGH", "JWT", "Untrusted key-source header (jku/x5u/jwk) prohibited"});
  }
  if (std::string kid = hdr.value("kid", "");
      absl::StrContains(kid, "..") || absl::StrContains(kid, "/") || absl::StrContains(kid, "'")) {
    out.violations.push_back({"JWT-KID-INJ", "HIGH", "JWT", fmt::format("Unsafe kid value '{}'", kid)});
  }

  // Constant-time HS256 verification via `crypto-hmac` + `crypto-sha256` + `libsodium`
  if (!pol.hs256_secret.empty() && out.jwt_alg == "HS256") {
    std::string signing_in = fmt::format("{}.{}", segs[0], segs[1]);
    std::array<unsigned char, 32> mac{};
    Curl_hmacit(&Curl_HMAC_SHA256,
                reinterpret_cast<const unsigned char*>(pol.hs256_secret.data()), pol.hs256_secret.size(),
                reinterpret_cast<const unsigned char*>(signing_in.data()), signing_in.size(),
                mac.data());
    bool valid = (s_raw->size() == mac.size()) && (sodium_memcmp(s_raw->data(), mac.data(), mac.size()) == 0);
    out.jwt_sig_status = valid ? "VALID" : "INVALID";
    if (!valid) out.violations.push_back({"JWT-SIG-BAD", "CRITICAL", "JWT", "HS256 HMAC verification failed"});
  }

  // Extract RFC 8705 confirmation thumbprint `cnf["x5t#S256"]`
  if (pay.contains("cnf") && pay["cnf"].is_object() && pay["cnf"].contains("x5t#S256") &&
      pay["cnf"]["x5t#S256"].is_string()) {
    out.jwt_cnf_x5t_s256 = pay["cnf"]["x5t#S256"].get<std::string>();
  }

  // Redact forbidden PII claims before logging
  out.redacted_jwt_claims = pay;
  if (out.redacted_jwt_claims.is_object()) {
    for (auto& [k, v] : out.redacted_jwt_claims.items()) {
      if (pol.forbidden_pii_claims.contains(absl::AsciiStrToLower(k))) {
        out.violations.push_back({"JWT-PII", "MEDIUM", "JWT", fmt::format("Unencrypted PII claim '{}' leaked in JWS", k)});
        v = "<REDACTED>";
      }
    }
  }

  // Temporal, issuer & audience invariants via `absl::Time`
  const absl::Time now = pol.now_override.value_or(absl::Now());
  const absl::Duration skew = absl::Seconds(pol.clock_skew_sec);
  if (!pay.contains("exp") || !pay["exp"].is_number_integer()) {
    out.violations.push_back({"JWT-NO-EXP", "HIGH", "JWT", "Missing mandatory 'exp' claim"});
  } else {
    absl::Time exp_t = absl::FromUnixSeconds(pay["exp"].get<int64_t>());
    if (now > exp_t + skew) {
      out.violations.push_back({"JWT-EXPIRED", "HIGH", "JWT",
                                fmt::format("Expired at {}", absl::FormatTime(absl::RFC3339_sec, exp_t, absl::UTCTimeZone()))});
    }
    if (pay.contains("iat") && pay["iat"].is_number_integer()) {
      int64_t ttl = absl::ToInt64Seconds(exp_t - absl::FromUnixSeconds(pay["iat"].get<int64_t>()));
      if (ttl > pol.max_jwt_ttl_sec) {
        out.violations.push_back({"JWT-TTL", "MEDIUM", "JWT",
                                  fmt::format("TTL {}s exceeds zero-trust policy cap {}s", ttl, pol.max_jwt_ttl_sec)});
      }
    }
  }
  if (pay.contains("nbf") && pay["nbf"].is_number_integer() &&
      now + skew < absl::FromUnixSeconds(pay["nbf"].get<int64_t>())) {
    out.violations.push_back({"JWT-NBF", "HIGH", "JWT", "Token not yet valid (nbf in future)"});
  }
  if (!pol.expected_issuer.empty() && pay.value("iss", "") != pol.expected_issuer) {
    out.violations.push_back({"JWT-ISS", "HIGH", "JWT",
                              fmt::format("Issuer '{}' != '{}'", pay.value("iss", "<none>"), pol.expected_issuer)});
  }
  if (!pol.expected_audience.empty()) {
    const auto& a = pay.contains("aud") ? pay["aud"] : json();
    bool ok = (a.is_string() && a.get<std::string>() == pol.expected_audience) ||
              (a.is_array() && std::ranges::any_of(a, [&](const json& x) {
                 return x.is_string() && x.get<std::string>() == pol.expected_audience;
               }));
    if (!ok) out.violations.push_back({"JWT-AUD", "HIGH", "JWT", fmt::format("Audience '{}' absent", pol.expected_audience)});
  }
}

// ---------------------------------------------------------------------------
// Layer 2: mTLS PEM Chain Decoding via `curlx_base64_decode` + `OpenSSL::Crypto`
// (ZERO hand-rolled ASN.1 DER parser!)
// ---------------------------------------------------------------------------
static std::string x509_name_str(X509_NAME* nm) {
  if (!nm) return "<none>";
  char buf[256]{};
  X509_NAME_oneline(nm, buf, sizeof(buf) - 1);
  return buf;
}

static void evaluate_pem_chain_layer(std::string_view pem_text,
                                     const ZeroTrustPolicy& pol,
                                     AdmissionVerdict& out) {
  static const RE2 kPemRe(R"(-----BEGIN ([A-Z0-9 -]+)-----\r?\n([\s\S]*?)\r?\n-----END ([A-Z0-9 -]+)-----)");
  re2::StringPiece sp(pem_text.data(), pem_text.size());
  std::string beg, body, end;

  while (RE2::FindAndConsume(&sp, kPemRe, &beg, &body, &end)) {
    CertSummary cs;
    cs.pem_label = beg;
    cs.is_private_key = absl::StrContains(beg, "PRIVATE KEY");

    if (beg != end) {
      out.violations.push_back({"PEM-ARMOR", "CRITICAL", "MTLS-PEM",
                                fmt::format("Mismatched armor BEGIN '{}' vs END '{}'", beg, end)});
    }
    if (cs.is_private_key) {
      out.violations.push_back({"PEM-PRIV-LEAK", "CRITICAL", "MTLS-PEM",
                                fmt::format("Private key ('{}') transmitted inside client mTLS bundle!", beg)});
    }

    auto der = b64_decode_std(body);
    if (!der || der->empty()) {
      out.violations.push_back({"PEM-B64", "CRITICAL", "MTLS-PEM", "Invalid Base64 armor in PEM block"});
      continue;
    }

    cs.x5t_s256_b64url = rfc8705_cert_thumbprint(*der);

    if (beg == "CERTIFICATE") {
      const unsigned char* p = der->data();
      std::unique_ptr<X509, decltype(&X509_free)> x509(
          d2i_X509(nullptr, &p, static_cast<long>(der->size())), &X509_free);
      if (!x509) {
        out.violations.push_back({"X509-PARSE", "CRITICAL", "MTLS-PEM", "OpenSSL d2i_X509 failed to decode DER certificate"});
      } else {
        cs.subject = x509_name_str(X509_get_subject_name(x509.get()));
        cs.issuer = x509_name_str(X509_get_issuer_name(x509.get()));
        int sig_nid = X509_get_signature_nid(x509.get());
        cs.sig_alg = (sig_nid != NID_undef) ? OBJ_nid2ln(sig_nid) : "unknown";
        if (pol.forbidden_sig_algs.contains(cs.sig_alg)) {
          out.violations.push_back({"X509-WEAK-SIG", "CRITICAL", "MTLS-PEM",
                                    fmt::format("Deprecated certificate signature algorithm '{}'", cs.sig_alg)});
        }
        if (EVP_PKEY* pkey = X509_get0_pubkey(x509.get())) {
          cs.key_bits = EVP_PKEY_bits(pkey);
          int base_id = EVP_PKEY_base_id(pkey);
          cs.key_type = OBJ_nid2sn(base_id);
          if (base_id == EVP_PKEY_RSA && cs.key_bits < pol.min_rsa_bits) {
            out.violations.push_back({"X509-WEAK-KEY", "HIGH", "MTLS-PEM",
                                      fmt::format("RSA key {} bits < policy minimum {}", cs.key_bits, pol.min_rsa_bits)});
          } else if (base_id == EVP_PKEY_EC && cs.key_bits < pol.min_ec_bits) {
            out.violations.push_back({"X509-WEAK-KEY", "HIGH", "MTLS-PEM",
                                      fmt::format("EC key {} bits < policy minimum {}", cs.key_bits, pol.min_ec_bits)});
          }
        }
        if (X509_cmp_current_time(X509_get0_notAfter(x509.get())) < 0) {
          cs.expired = true;
          out.violations.push_back({"X509-EXPIRED", "CRITICAL", "MTLS-PEM",
                                    fmt::format("Client certificate '{}' has expired", cs.subject)});
        }
      }
      if (out.leaf_cert_x5t_s256.empty()) out.leaf_cert_x5t_s256 = cs.x5t_s256_b64url;
    }
    out.pem_blocks.push_back(std::move(cs));
  }
}

// ---------------------------------------------------------------------------
// Layer 3: Inline RFC 2397 `data:` URI Audit via `curlx_base64_decode` + `libmagic`
// (ZERO hand-rolled magic-byte sniffer!)
// ---------------------------------------------------------------------------
class MagicMimeSniffer {
 public:
  MagicMimeSniffer() : cookie_(magic_open(MAGIC_MIME_TYPE | MAGIC_ERROR)) {
    if (cookie_) magic_load(cookie_, nullptr);
  }
  ~MagicMimeSniffer() { if (cookie_) magic_close(cookie_); }
  MagicMimeSniffer(const MagicMimeSniffer&) = delete;
  MagicMimeSniffer& operator=(const MagicMimeSniffer&) = delete;

  std::string sniff(std::span<const uint8_t> data) const {
    if (!cookie_ || data.empty()) return "application/octet-stream";
    const char* m = magic_buffer(cookie_, data.data(), data.size());
    return m ? absl::AsciiStrToLower(m) : "application/octet-stream";
  }

 private:
  magic_t cookie_ = nullptr;
};

static void evaluate_data_uris_layer(const std::vector<std::string>& uris,
                                     const ZeroTrustPolicy& pol,
                                     const MagicMimeSniffer& sniffer,
                                     AdmissionVerdict& out) {
  static const RE2 kDataRe(R"(^data:([^,;]*)(;[^,]*)?,([\s\S]*)$)");
  for (const auto& uri : uris) {
    DataUriSummary ds;
    std::string mt, params, payload;
    if (!RE2::FullMatch(uri, kDataRe, &mt, &params, &payload)) {
      out.violations.push_back({"DATA-FMT", "HIGH", "DATA-URI", "Malformed RFC 2397 data: URI"});
      continue;
    }
    ds.declared_mime = mt.empty() ? "text/plain" : absl::AsciiStrToLower(mt);
    bool is_b64 = absl::StrContainsIgnoreCase(params, "base64");

    std::vector<uint8_t> bytes;
    if (is_b64) {
      auto d = b64_decode_std(payload);
      if (!d) {
        out.violations.push_back({"DATA-B64", "HIGH", "DATA-URI", "Invalid Base64 body in data: URI"});
        continue;
      }
      bytes = std::move(*d);
    } else {
      bytes.assign(payload.begin(), payload.end());
    }

    ds.decoded_bytes = bytes.size();
    auto d32 = sha256_raw(bytes);
    ds.sha256_hex = absl::BytesToHexString(std::string_view(reinterpret_cast<const char*>(d32.data()), d32.size()));
    ds.sniffed_mime = sniffer.sniff(bytes);

    bool ok = true;
    if (ds.decoded_bytes > pol.max_data_uri_bytes) {
      ok = false;
      out.violations.push_back({"DATA-SIZE", "MEDIUM", "DATA-URI",
                                fmt::format("Payload {} bytes > policy limit {}", ds.decoded_bytes, pol.max_data_uri_bytes)});
    }
    if (!pol.allowed_data_mimes.contains(ds.declared_mime)) {
      ok = false;
      out.violations.push_back({"DATA-MIME-DENY", "HIGH", "DATA-URI",
                                fmt::format("Declared MIME '{}' not in policy allowlist", ds.declared_mime)});
    }
    if (ds.sniffed_mime != "application/octet-stream" && ds.sniffed_mime != ds.declared_mime) {
      ok = false;
      out.violations.push_back({"DATA-POLYGLOT", "CRITICAL", "DATA-URI",
                                fmt::format("libmagic polyglot mismatch: declared '{}' != sniffed '{}'",
                                            ds.declared_mime, ds.sniffed_mime)});
    }
    ds.allowed = ok;
    out.attachments.push_back(std::move(ds));
  }
}

// ---------------------------------------------------------------------------
// Unified Zero-Trust Cross-Envelope Admission Evaluation (RFC 8705 Binding!)
// ---------------------------------------------------------------------------
AdmissionVerdict evaluate_request_bundle(const RequestEnvelope& req,
                                         const ZeroTrustPolicy& pol,
                                         const MagicMimeSniffer& sniffer) {
  AdmissionVerdict v;
  v.request_id = req.request_id;

  evaluate_jwt_layer(req.bearer_jwt, pol, v);
  if (!req.mtls_pem_chain.empty()) evaluate_pem_chain_layer(req.mtls_pem_chain, pol, v);
  evaluate_data_uris_layer(req.inline_data_uris, pol, sniffer, v);

  // RFC 8705 Cross-Layer Cryptographic Binding: JWT cnf.x5t#S256 == Client Cert Base64URL(SHA-256(DER))
  if (pol.require_mtls_binding) {
    if (v.jwt_cnf_x5t_s256.empty() || v.leaf_cert_x5t_s256.empty()) {
      v.violations.push_back({"RFC8705-MISSING", "CRITICAL", "RFC8705-BINDING",
                              "Zero-trust policy requires mTLS cert-bound JWT (missing cnf.x5t#S256 or client PEM cert)"});
    } else if (v.jwt_cnf_x5t_s256.size() != v.leaf_cert_x5t_s256.size() ||
               sodium_memcmp(v.jwt_cnf_x5t_s256.data(), v.leaf_cert_x5t_s256.data(), v.jwt_cnf_x5t_s256.size()) != 0) {
      v.violations.push_back({"RFC8705-MISMATCH", "CRITICAL", "RFC8705-BINDING",
                              fmt::format("Stolen-token alert: JWT cnf.x5t#S256 '{}' != mTLS leaf cert '{}'",
                                          v.jwt_cnf_x5t_s256, v.leaf_cert_x5t_s256)});
    } else {
      v.rfc8705_bound = true;
    }
  }

  bool any_blocking = std::ranges::any_of(v.violations, [](const PolicyViolation& pv) {
    return pv.severity == "CRITICAL" || pv.severity == "HIGH";
  });
  v.decision = any_blocking ? "DENY" : "ALLOW";
  return v;
}

// ---------------------------------------------------------------------------
// Self-Test (Generates a real ephemeral OpenSSL X.509 cert + RFC 8705 JWT)
// ---------------------------------------------------------------------------
static std::string make_ephemeral_self_signed_pem() {
  std::unique_ptr<EVP_PKEY, decltype(&EVP_PKEY_free)> pkey(EVP_EC_gen("P-256"), &EVP_PKEY_free);
  std::unique_ptr<X509, decltype(&X509_free)> cert(X509_new(), &X509_free);
  ASN1_INTEGER_set(X509_get_serialNumber(cert.get()), 1);
  X509_gmtime_adj(X509_getm_notBefore(cert.get()), -60);
  X509_gmtime_adj(X509_getm_notAfter(cert.get()), 86400);
  X509_set_pubkey(cert.get(), pkey.get());
  X509_NAME* nm = X509_get_subject_name(cert.get());
  X509_NAME_add_entry_by_txt(nm, "CN", MBSTRING_ASC, reinterpret_cast<const unsigned char*>("svc-checkout.acme.internal"), -1, -1, 0);
  X509_set_issuer_name(cert.get(), nm);
  X509_sign(cert.get(), pkey.get(), EVP_sha256());

  int der_len = i2d_X509(cert.get(), nullptr);
  std::vector<uint8_t> der(static_cast<size_t>(der_len));
  unsigned char* outp = der.data();
  i2d_X509(cert.get(), &outp);
  return fmt::format("-----BEGIN CERTIFICATE-----\n{}\n-----END CERTIFICATE-----\n", b64_encode_std(der));
}

int run_self_test() {
  MagicMimeSniffer sniffer;
  ZeroTrustPolicy pol;
  pol.hs256_secret = "zero-trust-gateway-hmac-secret-key-2025-minimum-32-bytes";
  pol.expected_issuer = "https://idp.acme.example";
  pol.expected_audience = "payments-gateway";
  pol.now_override = absl::FromUnixSeconds(1760530200);

  std::string client_pem = make_ephemeral_self_signed_pem();
  // Extract thumbprint from the generated cert
  AdmissionVerdict tmp_v;
  evaluate_pem_chain_layer(client_pem, pol, tmp_v);
  const std::string thumb = tmp_v.leaf_cert_x5t_s256;

  // Case 1: Valid RFC 8705 mTLS-bound request -> ALLOW
  std::string good_jwt = sign_hs256_jwt(
      {{"alg", "HS256"}, {"typ", "JWT"}},
      {{"iss", pol.expected_issuer}, {"aud", pol.expected_audience}, {"sub", "svc-checkout"},
       {"iat", 1760530000}, {"exp", 1760532000}, {"cnf", {{"x5t#S256", thumb}}}},
      pol.hs256_secret);
  auto v_allow = evaluate_request_bundle({"req-valid-8705", "Bearer " + good_jwt, client_pem, {}}, pol, sniffer);
  if (v_allow.decision != "ALLOW" || !v_allow.rfc8705_bound) {
    fmt::print(stderr, "FAIL: valid RFC 8705 bound request was denied\n");
    return 1;
  }

  // Case 2: Stolen JWT replayed over a DIFFERENT mTLS cert + polyglot SVG/PNG attachment -> DENY
  std::string stolen_jwt = sign_hs256_jwt(
      {{"alg", "HS256"}, {"typ", "JWT"}},
      {{"iss", pol.expected_issuer}, {"aud", pol.expected_audience}, {"sub", "svc-checkout"},
       {"email", "leaked@acme.example"}, {"iat", 1760530000}, {"exp", 1760532000},
       {"cnf", {{"x5t#S256", "DIFFERENT_THUMBPRINT_REPLAYED_TOKEN_000000"}}}},
      pol.hs256_secret);
  const std::array<uint8_t, 8> png = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
  std::string bad_uri = fmt::format("data:image/svg+xml;base64,{}", b64_encode_std(png));
  auto v_deny = evaluate_request_bundle({"req-stolen-replay", stolen_jwt, client_pem, {bad_uri}}, pol, sniffer);
  auto has = [](const AdmissionVerdict& v, std::string_view code) {
    return std::ranges::any_of(v.violations, [&](const PolicyViolation& pv) { return pv.code == code; });
  };
  if (v_deny.decision != "DENY" || !has(v_deny, "RFC8705-MISMATCH") ||
      !has(v_deny, "DATA-MIME-DENY") || !has(v_deny, "JWT-PII")) {
    fmt::print(stderr, "FAIL: stolen-token replay or data: URI violation missed\n");
    return 1;
  }

  tabulate::Table tbl;
  tbl.add_row({"REQUEST", "DECISION", "JWT_SIG", "RFC8705_BOUND", "VIOLATIONS"});
  tbl.add_row({v_allow.request_id, v_allow.decision, v_allow.jwt_sig_status, "YES", std::to_string(v_allow.violations.size())});
  tbl.add_row({v_deny.request_id, v_deny.decision, v_deny.jwt_sig_status, "NO", std::to_string(v_deny.violations.size())});
  std::cout << tbl << "\n";
  fmt::print("\nSELF-TEST PASSED (RFC 8705 mTLS-bound JWT + OpenSSL X.509 + libmagic + curlx_base64/url verified).\n");
  return 0;
}

}  // namespace zt_gate

int main(int argc, char** argv) {
  CLI::App app{"Zero-Trust RFC 8705 mTLS-Bound JWT, PEM Chain & data: URI Admission Policy Gate"};
  bool self_test = false;
  std::string policy_file, jwt_tok, pem_file;
  std::vector<std::string> data_uris;

  app.add_option("--policy,-p", policy_file, "Zero-trust YAML policy file");
  app.add_option("--jwt,-t", jwt_tok, "Bearer JWT token");
  app.add_option("--pem,-c", pem_file, "Client mTLS PEM certificate chain file");
  app.add_option("--data-uri,-d", data_uris, "Inline RFC 2397 data: URI attachment(s)");
  app.add_flag("--self-test", self_test, "Run built-in verification suite");
  auto* st = app.add_subcommand("selftest", "Run built-in verification suite");

  CLI11_PARSE(app, argc, argv);
  if (self_test || st->parsed()) return zt_gate::run_self_test();

  auto slurp = [](const std::string& p) {
    std::ifstream f(p);
    return std::string((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
  };
  zt_gate::ZeroTrustPolicy pol = policy_file.empty() ? zt_gate::ZeroTrustPolicy{} : zt_gate::load_policy_yaml(slurp(policy_file));
  std::string pem_txt = pem_file.empty() ? "" : slurp(pem_file);
  zt_gate::MagicMimeSniffer sniffer;
  auto verdict = zt_gate::evaluate_request_bundle({"cli-req", jwt_tok, pem_txt, data_uris}, pol, sniffer);
  fmt::print("{}\n", nlohmann::json(verdict).dump(2));
  return verdict.decision == "ALLOW" ? 0 : 1;
}
