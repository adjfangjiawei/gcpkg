// artifact-merkle-verifier: Release Artifact Merkle-Tree Manifest Signer, Fast Pre-Filter & Tamper Verifier.
// Independent workspace project composing:
//   - `ports/curl/crypto-sha256` (FIPS 180-4 SHA-256 leaf & Merkle interior node hashing + HMAC_SHA256)
//   - `ports/curl/crypto-hmac`   (RFC 2104 HMAC-SHA256 manifest authentication seal)
//   - `ports/curl/base64`        (Base64URL signature & proof encoding)
//   - `ports/xxhash--cyan4973/xxh64` (third-party ultra-fast 64-bit pre-filter checksum)
//
// Capabilities:
//   - Recursively walks any release directory tree in deterministic sorted POSIX relative-path order
//   - Computes dual digests per file: fast XXH64 pre-filter + cryptographic SHA-256 leaf digest
//   - Builds a domain-separated binary Merkle Tree (leaf=SHA256(0x00||path||0x00||file_sha256),
//     node=SHA256(0x01||left||right)) and generates/verifies Merkle inclusion proofs for any file!
//   - Seals the manifest with an HMAC-SHA256 Base64URL signature using a shared release key
//   - Verifies directory trees against signed manifests: detects signature forgery, Merkle root mismatch,
//     modified files (fast XXH64 + cryptographic SHA-256), deleted files, and unexpected injected files
//   - Supports `sign`, `verify`, `prove`, and comprehensive `--self-test` modes

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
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

#include <curl/curl.h>
#include <curl_atom/base64.h>
#include <curl_atom/hmac.h>
#include <curl_atom/sha256.h>
#include <xxhash.h>

namespace fs = std::filesystem;

namespace merkle {

using Digest32 = std::array<uint8_t, 32>;

struct FileRecord {
  std::string rel_path;
  uint64_t size = 0;
  uint64_t xxh64 = 0;
  Digest32 sha256{};
  Digest32 leaf_hash{};
};

struct ProofStep {
  bool sibling_is_right = true;
  Digest32 sibling_hash{};
};

struct InclusionProof {
  std::string rel_path;
  Digest32 leaf_hash{};
  std::vector<ProofStep> steps;
  Digest32 root{};
};

struct SignedManifest {
  int schema_version = 1;
  std::string root_hex;
  std::string signature_b64url;
  std::vector<FileRecord> files;
};

struct VerifyFinding {
  std::string kind;   // SIGNATURE_INVALID | MERKLE_MISMATCH | MODIFIED | MISSING | EXTRA
  std::string path;
  std::string detail;
};

struct VerifyReport {
  bool ok = false;
  bool signature_valid = false;
  bool merkle_root_valid = false;
  size_t verified_files = 0;
  size_t fast_xxh64_catches = 0;
  std::vector<VerifyFinding> findings;
};

static std::string to_hex(const uint8_t* data, size_t len) {
  static const char kHex[] = "0123456789abcdef";
  std::string out;
  out.reserve(len * 2);
  for (size_t i = 0; i < len; ++i) {
    out.push_back(kHex[(data[i] >> 4) & 0xF]);
    out.push_back(kHex[data[i] & 0xF]);
  }
  return out;
}

static std::string digest_to_hex(const Digest32& d) {
  return to_hex(d.data(), d.size());
}

static std::string u64_to_hex(uint64_t v) {
  char buf[20];
  std::snprintf(buf, sizeof(buf), "%016llx", static_cast<unsigned long long>(v));
  return buf;
}

static std::optional<Digest32> hex_to_digest(std::string_view hex) {
  if (hex.size() != 64) return std::nullopt;
  Digest32 d{};
  auto nibble = [](char c) -> int {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
  };
  for (size_t i = 0; i < 32; ++i) {
    int hi = nibble(hex[i * 2]);
    int lo = nibble(hex[i * 2 + 1]);
    if (hi < 0 || lo < 0) return std::nullopt;
    d[i] = static_cast<uint8_t>((hi << 4) | lo);
  }
  return d;
}

// Constant-time byte comparison for HMAC signatures
static bool ct_equal(const uint8_t* a, const uint8_t* b, size_t n) {
  uint8_t diff = 0;
  for (size_t i = 0; i < n; ++i) diff |= static_cast<uint8_t>(a[i] ^ b[i]);
  return diff == 0;
}

static Digest32 sha256_bytes(const void* data, size_t len) {
  Digest32 out{};
  Curl_sha256it(out.data(), static_cast<const unsigned char*>(data), len);
  return out;
}

static Digest32 compute_leaf_hash(const std::string& rel_path, uint64_t size, const Digest32& file_sha) {
  // Domain-separated leaf: 0x00 || rel_path || 0x00 || size_le64 || file_sha256
  std::vector<uint8_t> buf;
  buf.reserve(1 + rel_path.size() + 1 + 8 + 32);
  buf.push_back(0x00);
  buf.insert(buf.end(), rel_path.begin(), rel_path.end());
  buf.push_back(0x00);
  for (int i = 0; i < 8; ++i) buf.push_back(static_cast<uint8_t>((size >> (i * 8)) & 0xFF));
  buf.insert(buf.end(), file_sha.begin(), file_sha.end());
  return sha256_bytes(buf.data(), buf.size());
}

static Digest32 compute_node_hash(const Digest32& left, const Digest32& right) {
  // Domain-separated internal node: 0x01 || left || right
  std::array<uint8_t, 65> buf{};
  buf[0] = 0x01;
  std::memcpy(buf.data() + 1, left.data(), 32);
  std::memcpy(buf.data() + 33, right.data(), 32);
  return sha256_bytes(buf.data(), buf.size());
}

static std::optional<std::vector<uint8_t>> read_file_bytes(const fs::path& p) {
  std::ifstream ifs(p, std::ios::binary);
  if (!ifs) return std::nullopt;
  ifs.seekg(0, std::ios::end);
  auto sz = ifs.tellg();
  if (sz < 0) return std::nullopt;
  ifs.seekg(0, std::ios::beg);
  std::vector<uint8_t> data(static_cast<size_t>(sz));
  if (sz > 0 && !ifs.read(reinterpret_cast<char*>(data.data()), sz)) return std::nullopt;
  return data;
}

// Hash a single file using BOTH third-party xxhash/xxh64 and ports/curl/crypto-sha256
std::optional<FileRecord> hash_single_file(const fs::path& root, const fs::path& full_path) {
  auto bytes = read_file_bytes(full_path);
  if (!bytes) return std::nullopt;
  FileRecord rec;
  rec.rel_path = fs::relative(full_path, root).generic_string();
  rec.size = bytes->size();
  // Fast non-cryptographic 64-bit digest via third-party `ports/xxhash--cyan4973/xxh64`
  rec.xxh64 = static_cast<uint64_t>(XXH64(bytes->data(), bytes->size(), 0));
  // Cryptographic FIPS 180-4 SHA-256 via `ports/curl/crypto-sha256`
  rec.sha256 = sha256_bytes(bytes->data(), bytes->size());
  rec.leaf_hash = compute_leaf_hash(rec.rel_path, rec.size, rec.sha256);
  return rec;
}

std::vector<FileRecord> scan_directory_tree(const fs::path& root, const std::string& ignore_name = "") {
  std::vector<fs::path> paths;
  for (const auto& entry : fs::recursive_directory_iterator(root)) {
    if (entry.is_regular_file()) {
      std::string rel = fs::relative(entry.path(), root).generic_string();
      if (!ignore_name.empty() && rel == ignore_name) continue;
      paths.push_back(entry.path());
    }
  }
  std::sort(paths.begin(), paths.end(), [&](const fs::path& a, const fs::path& b) {
    return fs::relative(a, root).generic_string() < fs::relative(b, root).generic_string();
  });
  std::vector<FileRecord> recs;
  recs.reserve(paths.size());
  for (const auto& p : paths) {
    if (auto r = hash_single_file(root, p)) recs.push_back(std::move(*r));
  }
  return recs;
}

// Build complete Merkle tree levels (level[0] = leaves, level.back()[0] = root)
std::vector<std::vector<Digest32>> build_merkle_levels(const std::vector<FileRecord>& files) {
  std::vector<std::vector<Digest32>> levels;
  std::vector<Digest32> cur;
  if (files.empty()) {
    cur.push_back(sha256_bytes("EMPTY-TREE", 10));
    levels.push_back(cur);
    return levels;
  }
  cur.reserve(files.size());
  for (const auto& f : files) cur.push_back(f.leaf_hash);
  levels.push_back(cur);
  while (cur.size() > 1) {
    std::vector<Digest32> next;
    next.reserve((cur.size() + 1) / 2);
    for (size_t i = 0; i < cur.size(); i += 2) {
      const Digest32& left = cur[i];
      const Digest32& right = (i + 1 < cur.size()) ? cur[i + 1] : cur[i];
      next.push_back(compute_node_hash(left, right));
    }
    levels.push_back(next);
    cur = std::move(next);
  }
  return levels;
}

Digest32 merkle_root(const std::vector<FileRecord>& files) {
  auto lv = build_merkle_levels(files);
  return lv.back()[0];
}

std::optional<InclusionProof> generate_inclusion_proof(const std::vector<FileRecord>& files,
                                                       const std::string& target_rel) {
  size_t idx = files.size();
  for (size_t i = 0; i < files.size(); ++i) {
    if (files[i].rel_path == target_rel) { idx = i; break; }
  }
  if (idx == files.size()) return std::nullopt;

  auto levels = build_merkle_levels(files);
  InclusionProof proof;
  proof.rel_path = target_rel;
  proof.leaf_hash = files[idx].leaf_hash;
  proof.root = levels.back()[0];

  size_t cur_idx = idx;
  for (size_t lv = 0; lv + 1 < levels.size(); ++lv) {
    const auto& row = levels[lv];
    ProofStep st;
    if (cur_idx % 2 == 0) {
      st.sibling_is_right = true;
      st.sibling_hash = (cur_idx + 1 < row.size()) ? row[cur_idx + 1] : row[cur_idx];
    } else {
      st.sibling_is_right = false;
      st.sibling_hash = row[cur_idx - 1];
    }
    proof.steps.push_back(st);
    cur_idx /= 2;
  }
  return proof;
}

bool verify_inclusion_proof(const InclusionProof& proof) {
  Digest32 cur = proof.leaf_hash;
  for (const auto& st : proof.steps) {
    cur = st.sibling_is_right ? compute_node_hash(cur, st.sibling_hash)
                              : compute_node_hash(st.sibling_hash, cur);
  }
  return ct_equal(cur.data(), proof.root.data(), 32);
}

// Compute canonical payload to be authenticated by HMAC-SHA256
std::string canonical_manifest_body(const SignedManifest& m) {
  std::ostringstream os;
  os << "SCHEMA " << m.schema_version << "\n";
  os << "MERKLE_ROOT " << m.root_hex << "\n";
  os << "COUNT " << m.files.size() << "\n";
  for (const auto& f : m.files) {
    os << "FILE " << f.size << " " << u64_to_hex(f.xxh64) << " "
       << digest_to_hex(f.sha256) << " " << f.rel_path << "\n";
  }
  return os.str();
}

// Sign canonical manifest body with HMAC-SHA256 + Base64URL via curl atoms
std::string sign_hmac_b64url(const std::string& body, const std::string& key) {
  Digest32 mac{};
  Curl_hmacit(&Curl_HMAC_SHA256,
              reinterpret_cast<const unsigned char*>(key.data()), key.size(),
              reinterpret_cast<const unsigned char*>(body.data()), body.size(),
              mac.data());
  char* b64 = nullptr;
  size_t b64len = 0;
  if (curlx_base64url_encode(reinterpret_cast<const char*>(mac.data()), mac.size(),
                             &b64, &b64len) != CURLE_OK || !b64) {
    return "";
  }
  std::string out(b64, b64len);
  std::free(b64);
  return out;
}

bool verify_hmac_b64url(const std::string& body, const std::string& key, const std::string& sig_b64url) {
  std::string expected = sign_hmac_b64url(body, key);
  if (expected.size() != sig_b64url.size() || expected.empty()) return false;
  return ct_equal(reinterpret_cast<const uint8_t*>(expected.data()),
                  reinterpret_cast<const uint8_t*>(sig_b64url.data()), expected.size());
}

SignedManifest create_signed_manifest(const fs::path& dir, const std::string& key,
                                      const std::string& ignore_name = "") {
  SignedManifest m;
  m.files = scan_directory_tree(dir, ignore_name);
  m.root_hex = digest_to_hex(merkle_root(m.files));
  std::string body = canonical_manifest_body(m);
  m.signature_b64url = sign_hmac_b64url(body, key);
  return m;
}

std::string serialize_manifest(const SignedManifest& m) {
  return canonical_manifest_body(m) + "HMAC_SHA256_B64URL " + m.signature_b64url + "\n";
}

std::optional<SignedManifest> parse_manifest(const std::string& text) {
  SignedManifest m;
  std::istringstream iss(text);
  std::string line;
  while (std::getline(iss, line)) {
    if (line.empty()) continue;
    std::istringstream ls(line);
    std::string tag;
    ls >> tag;
    if (tag == "SCHEMA") {
      ls >> m.schema_version;
    } else if (tag == "MERKLE_ROOT") {
      ls >> m.root_hex;
    } else if (tag == "HMAC_SHA256_B64URL") {
      ls >> m.signature_b64url;
    } else if (tag == "FILE") {
      FileRecord r;
      std::string xxh_hex, sha_hex;
      if (!(ls >> r.size >> xxh_hex >> sha_hex)) return std::nullopt;
      std::getline(ls, r.rel_path);
      if (!r.rel_path.empty() && r.rel_path[0] == ' ') r.rel_path.erase(0, 1);
      r.xxh64 = std::strtoull(xxh_hex.c_str(), nullptr, 16);
      auto d = hex_to_digest(sha_hex);
      if (!d) return std::nullopt;
      r.sha256 = *d;
      r.leaf_hash = compute_leaf_hash(r.rel_path, r.size, r.sha256);
      m.files.push_back(std::move(r));
    }
  }
  if (m.root_hex.size() != 64 || m.signature_b64url.empty()) return std::nullopt;
  return m;
}

VerifyReport verify_tree_against_manifest(const fs::path& dir,
                                          const SignedManifest& expected,
                                          const std::string& key,
                                          const std::string& ignore_name = "") {
  VerifyReport rep;
  std::string body = canonical_manifest_body(expected);
  rep.signature_valid = verify_hmac_b64url(body, key, expected.signature_b64url);
  if (!rep.signature_valid) {
    rep.findings.push_back({"SIGNATURE_INVALID", "<manifest>",
                            "HMAC-SHA256 signature verification failed (tampered manifest or wrong key)"});
  }

  auto actual_files = scan_directory_tree(dir, ignore_name);
  std::string actual_root = digest_to_hex(merkle_root(actual_files));
  rep.merkle_root_valid = (actual_root == expected.root_hex);
  if (!rep.merkle_root_valid) {
    rep.findings.push_back({"MERKLE_MISMATCH", "<tree>",
                            "Expected Merkle root " + expected.root_hex.substr(0, 16) +
                                "... got " + actual_root.substr(0, 16) + "..."});
  }

  std::map<std::string, const FileRecord*> exp_map, act_map;
  for (const auto& f : expected.files) exp_map[f.rel_path] = &f;
  for (const auto& f : actual_files) act_map[f.rel_path] = &f;

  for (const auto& [path, ef] : exp_map) {
    auto it = act_map.find(path);
    if (it == act_map.end()) {
      rep.findings.push_back({"MISSING", path, "Expected file missing from release tree"});
      continue;
    }
    const FileRecord* af = it->second;
    if (af->xxh64 != ef->xxh64) {
      rep.fast_xxh64_catches++;
    }
    if (af->size != ef->size || !ct_equal(af->sha256.data(), ef->sha256.data(), 32)) {
      rep.findings.push_back({"MODIFIED", path,
                              "Content tampered (xxh64 " + u64_to_hex(ef->xxh64) + " -> " +
                                  u64_to_hex(af->xxh64) + ", sha256 " +
                                  digest_to_hex(ef->sha256).substr(0, 12) + " -> " +
                                  digest_to_hex(af->sha256).substr(0, 12) + ")"});
    } else {
      rep.verified_files++;
    }
  }
  for (const auto& [path, _] : act_map) {
    if (exp_map.count(path) == 0) {
      rep.findings.push_back({"EXTRA", path, "Unexpected untracked file injected into release tree"});
    }
  }

  rep.ok = rep.signature_valid && rep.merkle_root_valid && rep.findings.empty();
  return rep;
}

int run_self_test() {
  // Build a realistic temporary release tree inside current working directory (never /tmp!)
  fs::path sandbox = fs::current_path() / ".merkle_selftest_tree";
  std::error_code ec;
  fs::remove_all(sandbox, ec);
  fs::create_directories(sandbox / "bin");
  fs::create_directories(sandbox / "lib");
  fs::create_directories(sandbox / "share/doc");

  auto write_f = [&](const char* rel, const std::string& body) {
    std::ofstream ofs(sandbox / rel, std::ios::binary);
    ofs << body;
  };
  write_f("bin/app", "ELF-PAYLOAD-RELEASE-v1.2.3-BINARY-DATA");
  write_f("lib/libcore.so", "SHARED-OBJECT-BYTES-0123456789ABCDEF");
  write_f("share/doc/LICENSE", "MIT License - Copyright 2026");
  write_f("share/doc/README.md", "# Release 1.2.3\nSigned with SHA-256 Merkle + XXH64.\n");

  const std::string key = "release-signing-key-2026-prod";
  auto manifest = create_signed_manifest(sandbox, key);
  std::string serialized = serialize_manifest(manifest);
  auto parsed = parse_manifest(serialized);
  if (!parsed) {
    std::cerr << "SELF-TEST FAIL: manifest round-trip parse failed\n";
    fs::remove_all(sandbox, ec);
    return 1;
  }

  // 1. Clean tree verification MUST pass
  auto clean_rep = verify_tree_against_manifest(sandbox, *parsed, key);
  if (!clean_rep.ok || clean_rep.verified_files != 4) {
    std::cerr << "SELF-TEST FAIL: clean verification failed\n";
    fs::remove_all(sandbox, ec);
    return 1;
  }

  // 2. Merkle inclusion proof for a single file MUST verify
  auto proof = generate_inclusion_proof(parsed->files, "lib/libcore.so");
  if (!proof || !verify_inclusion_proof(*proof)) {
    std::cerr << "SELF-TEST FAIL: Merkle inclusion proof failed\n";
    fs::remove_all(sandbox, ec);
    return 1;
  }
  // Tamper one bit of proof -> MUST fail
  proof->leaf_hash[0] ^= 0x01;
  if (verify_inclusion_proof(*proof)) {
    std::cerr << "SELF-TEST FAIL: tampered Merkle proof unexpectedly passed\n";
    fs::remove_all(sandbox, ec);
    return 1;
  }

  // 3. Wrong HMAC key -> MUST detect SIGNATURE_INVALID
  auto bad_key_rep = verify_tree_against_manifest(sandbox, *parsed, "wrong-key");
  if (bad_key_rep.signature_valid || bad_key_rep.ok) {
    std::cerr << "SELF-TEST FAIL: wrong HMAC key was accepted\n";
    fs::remove_all(sandbox, ec);
    return 1;
  }

  // 4. Tamper tree: modify 1 file, delete 1 file, inject 1 extra file
  write_f("bin/app", "ELF-PAYLOAD-TROJANIZED-BYTES!!");
  fs::remove(sandbox / "share/doc/LICENSE", ec);
  write_f("bin/backdoor.sh", "#!/bin/sh\necho pwn\n");

  auto tamper_rep = verify_tree_against_manifest(sandbox, *parsed, key);
  fs::remove_all(sandbox, ec);

  auto has_kind = [&](std::string_view k) {
    return std::any_of(tamper_rep.findings.begin(), tamper_rep.findings.end(),
                       [&](const VerifyFinding& f) { return f.kind == k; });
  };
  if (tamper_rep.ok || tamper_rep.fast_xxh64_catches < 1 ||
      !has_kind("MERKLE_MISMATCH") || !has_kind("MODIFIED") ||
      !has_kind("MISSING") || !has_kind("EXTRA")) {
    std::cerr << "SELF-TEST FAIL: tamper detection missed expected findings\n";
    return 1;
  }

  std::cout << "=== Artifact Merkle-Tree Manifest Signer & Tamper Verifier ===\n";
  std::cout << "Merkle Root (SHA-256) : " << manifest.root_hex << "\n";
  std::cout << "HMAC-SHA256 (B64URL)  : " << manifest.signature_b64url << "\n";
  std::cout << "Clean Verification    : PASS (" << clean_rep.verified_files << " files)\n";
  std::cout << "Tamper Detection      : CAUGHT " << tamper_rep.findings.size()
            << " issues (fast XXH64 pre-filter catches=" << tamper_rep.fast_xxh64_catches << "):\n";
  for (const auto& f : tamper_rep.findings) {
    std::cout << "  [" << std::left << std::setw(16) << f.kind << "] " << f.path << " -> " << f.detail << "\n";
  }
  std::cout << "\nSELF-TEST PASSED (SHA-256 Merkle tree + inclusion proofs + HMAC-SHA256/Base64URL + XXH64 pre-filter verified).\n";
  return 0;
}

}  // namespace merkle

int main(int argc, char** argv) {
  if (argc < 2) {
    std::cerr << "Usage:\n"
              << "  " << argv[0] << " --self-test\n"
              << "  " << argv[0] << " sign <dir> <key> [out-manifest]\n"
              << "  " << argv[0] << " verify <dir> <manifest> <key>\n"
              << "  " << argv[0] << " prove <manifest> <rel-path>\n";
    return 2;
  }
  std::string cmd = argv[1];
  if (cmd == "--self-test") return merkle::run_self_test();

  if (cmd == "sign" && argc >= 4) {
    auto m = merkle::create_signed_manifest(argv[2], argv[3]);
    std::string out = merkle::serialize_manifest(m);
    if (argc >= 5) {
      std::ofstream ofs(argv[4], std::ios::binary);
      ofs << out;
    } else {
      std::cout << out;
    }
    return 0;
  }
  if (cmd == "verify" && argc >= 5) {
    std::ifstream ifs(argv[3], std::ios::binary);
    if (!ifs) { std::cerr << "Cannot open manifest\n"; return 2; }
    std::ostringstream ss;
    ss << ifs.rdbuf();
    auto m = merkle::parse_manifest(ss.str());
    if (!m) { std::cerr << "Malformed manifest\n"; return 2; }
    auto rep = merkle::verify_tree_against_manifest(argv[2], *m, argv[4]);
    for (const auto& f : rep.findings) {
      std::cout << "[" << f.kind << "] " << f.path << ": " << f.detail << "\n";
    }
    std::cout << (rep.ok ? "VERIFIED OK\n" : "VERIFICATION FAILED\n");
    return rep.ok ? 0 : 1;
  }
  if (cmd == "prove" && argc >= 4) {
    std::ifstream ifs(argv[2], std::ios::binary);
    if (!ifs) { std::cerr << "Cannot open manifest\n"; return 2; }
    std::ostringstream ss;
    ss << ifs.rdbuf();
    auto m = merkle::parse_manifest(ss.str());
    if (!m) { std::cerr << "Malformed manifest\n"; return 2; }
    auto proof = merkle::generate_inclusion_proof(m->files, argv[3]);
    if (!proof) { std::cerr << "Path not found in manifest\n"; return 1; }
    std::cout << "Leaf : " << merkle::digest_to_hex(proof->leaf_hash) << "\n";
    for (size_t i = 0; i < proof->steps.size(); ++i) {
      std::cout << "Step " << i << " (" << (proof->steps[i].sibling_is_right ? "R" : "L")
                << "): " << merkle::digest_to_hex(proof->steps[i].sibling_hash) << "\n";
    }
    std::cout << "Root : " << merkle::digest_to_hex(proof->root)
              << " verified=" << (merkle::verify_inclusion_proof(*proof) ? "OK" : "FAIL") << "\n";
    return 0;
  }
  std::cerr << "Invalid arguments\n";
  return 2;
}
