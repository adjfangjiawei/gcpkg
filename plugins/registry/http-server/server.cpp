// Self-hosted native C++20 HTTP Port Registry Server (`gcpkg-registry-v1`, Boundary #80).
// Zero external dependencies (POSIX sockets / WinSock2 + C++20 std::filesystem + built-in SHA-256).
// Serves:
//   GET /v1/registry
//   GET /v1/ports
//   GET /v1/search?q=<query>
//   GET /v1/ports/<id>[?version=<ver>]
//   GET /v1/files/<relpath>
// Security: canonical path-escape rejection (403), automatic ancestor `_common.lua` discovery,
// ETag / If-None-Match 304 support, and <50ms SIGINT/SIGTERM graceful shutdown.

#include <algorithm>
#include <array>
#include <atomic>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

#ifdef _WIN32
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  include <winsock2.h>
#  include <ws2tcpip.h>
using sock_t = SOCKET;
static constexpr sock_t INVALID_SOCK = INVALID_SOCKET;
static void close_sock(sock_t s) { closesocket(s); }
#else
#  include <arpa/inet.h>
#  include <netinet/in.h>
#  include <poll.h>
#  include <sys/socket.h>
#  include <unistd.h>
using sock_t = int;
static constexpr sock_t INVALID_SOCK = -1;
static void close_sock(sock_t s) { close(s); }
#endif

namespace fs = std::filesystem;

static std::atomic<bool> g_stop{false};
static void on_signal(int) { g_stop.store(true, std::memory_order_relaxed); }

// Standard FIPS 180-4 SHA-256 (self-contained, zero external crypto library).
struct Sha256 {
    uint32_t h[8] = {
        0x6a09e667u, 0xbb67ae85u, 0x3c6ef372u, 0xa54ff53au,
        0x510e527fu, 0x9b05688cu, 0x1f83d9abu, 0x5be0cd19u
    };
    uint64_t total = 0;
    uint8_t buf[64]{};
    size_t len = 0;

    static inline uint32_t rotr(uint32_t x, uint32_t n) { return (x >> n) | (x << (32 - n)); }

    void compress(const uint8_t blk[64]) {
        static constexpr uint32_t K[64] = {
            0x428a2f98u,0x71374491u,0xb5c0fbcfu,0xe9b5dba5u,0x3956c25bu,0x59f111f1u,0x923f82a4u,0xab1c5ed5u,
            0xd807aa98u,0x12835b01u,0x243185beu,0x550c7dc3u,0x72be5d74u,0x80deb1feu,0x9bdc06a7u,0xc19bf174u,
            0xe49b69c1u,0xefbe4786u,0x0fc19dc6u,0x240ca1ccu,0x2de92c6fu,0x4a7484aau,0x5cb0a9dcu,0x76f988dau,
            0x983e5152u,0xa831c66du,0xb00327c8u,0xbf597fc7u,0xc6e00bf3u,0xd5a79147u,0x06ca6351u,0x14292967u,
            0x27b70a85u,0x2e1b2138u,0x4d2c6dfcu,0x53380d13u,0x650a7354u,0x766a0abbu,0x81c2c92eu,0x92722c85u,
            0xa2bfe8a1u,0xa81a664bu,0xc24b8b70u,0xc76c51a3u,0xd192e819u,0xd6990624u,0xf40e3585u,0x106aa070u,
            0x19a4c116u,0x1e376c08u,0x2748774cu,0x34b0bcb5u,0x391c0cb3u,0x4ed8aa4au,0x5b9cca4fu,0x682e6ff3u,
            0x748f82eeu,0x78a5636fu,0x84c87814u,0x8cc70208u,0x90befffau,0xa4506cebu,0xbef9a3f7u,0xc67178f2u
        };
        uint32_t w[64];
        for (int i = 0; i < 16; ++i)
            w[i] = (uint32_t(blk[4*i]) << 24) | (uint32_t(blk[4*i+1]) << 16) | (uint32_t(blk[4*i+2]) << 8) | blk[4*i+3];
        for (int i = 16; i < 64; ++i) {
            uint32_t s0 = rotr(w[i-15], 7) ^ rotr(w[i-15], 18) ^ (w[i-15] >> 3);
            uint32_t s1 = rotr(w[i-2], 17) ^ rotr(w[i-2], 19) ^ (w[i-2] >> 10);
            w[i] = w[i-16] + s0 + w[i-7] + s1;
        }
        uint32_t a=h[0], b=h[1], c=h[2], d=h[3], e=h[4], f=h[5], g=h[6], k=h[7];
        for (int i = 0; i < 64; ++i) {
            uint32_t S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
            uint32_t ch = (e & f) ^ ((~e) & g);
            uint32_t t1 = k + S1 + ch + K[i] + w[i];
            uint32_t S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
            uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
            uint32_t t2 = S0 + maj;
            k = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
        }
        h[0]+=a; h[1]+=b; h[2]+=c; h[3]+=d; h[4]+=e; h[5]+=f; h[6]+=g; h[7]+=k;
    }

    void update(const uint8_t* data, size_t n) {
        total += n;
        while (n > 0) {
            size_t take = std::min(n, 64 - len);
            std::memcpy(buf + len, data, take);
            len += take; data += take; n -= take;
            if (len == 64) { compress(buf); len = 0; }
        }
    }

    std::string hex() {
        uint64_t bits = total * 8;
        uint8_t pad = 0x80;
        update(&pad, 1);
        uint8_t zero = 0;
        while (len != 56) update(&zero, 1);
        uint8_t tail[8];
        for (int i = 7; i >= 0; --i) { tail[i] = uint8_t(bits & 0xff); bits >>= 8; }
        update(tail, 8);
        std::ostringstream oss;
        oss << std::hex << std::setfill('0');
        for (int i = 0; i < 8; ++i) oss << std::setw(8) << h[i];
        return oss.str();
    }
};

static std::string sha256_bytes(const std::string& s) {
    Sha256 ctx;
    ctx.update(reinterpret_cast<const uint8_t*>(s.data()), s.size());
    return ctx.hex();
}

static bool read_file_bytes(const fs::path& p, std::string& out) {
    std::ifstream ifs(p, std::ios::binary);
    if (!ifs) return false;
    std::ostringstream oss;
    oss << ifs.rdbuf();
    out = oss.str();
    return true;
}

static std::string json_esc(const std::string& s) {
    std::string o;
    o.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
            case '"': o += "\\\""; break;
            case '\\': o += "\\\\"; break;
            case '\n': o += "\\n"; break;
            case '\r': o += "\\r"; break;
            case '\t': o += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    o += buf;
                } else {
                    o.push_back(char(c));
                }
        }
    }
    return o;
}

static bool is_safe_rel(const std::string& rel) {
    if (rel.empty() || rel[0] == '/' || rel[0] == '\\') return false;
    if (rel.find("..") != std::string::npos || rel.find('\\') != std::string::npos) return false;
    return true;
}

static bool is_inside_root(const fs::path& cand, const fs::path& canonRoot) {
    std::error_code ec;
    fs::path c = fs::weakly_canonical(cand, ec);
    if (ec) return false;
    auto cs = c.generic_string();
    auto rs = canonRoot.generic_string();
    if (!rs.empty() && rs.back() == '/') rs.pop_back();
    return cs == rs || (cs.size() > rs.size() && cs.compare(0, rs.size(), rs) == 0 && cs[rs.size()] == '/');
}

struct PortEntry {
    std::string id;
    std::string version;
    std::string description;
    fs::path dir;
};

static std::string extract_yaml_scalar(const std::string& yaml, const std::string& key) {
    std::istringstream iss(yaml);
    std::string line;
    std::string pref = key + ":";
    while (std::getline(iss, line)) {
        if (line.compare(0, pref.size(), pref) == 0) {
            std::string val = line.substr(pref.size());
            size_t b = val.find_first_not_of(" \t\"'");
            if (b == std::string::npos) return "";
            size_t e = val.find_last_not_of(" \t\r\n\"'");
            return val.substr(b, e - b + 1);
        }
    }
    return "";
}

static std::vector<PortEntry> scan_ports(const fs::path& root) {
    std::vector<PortEntry> out;
    std::error_code ec;
    for (auto it = fs::recursive_directory_iterator(root, ec); it != fs::recursive_directory_iterator(); ++it) {
        if (it->is_directory() && it->path().filename() == "examples") {
            it.disable_recursion_pending();
            continue;
        }
        if (it->is_regular_file() && it->path().filename() == "features.yaml") {
            std::string txt;
            if (!read_file_bytes(it->path(), txt)) continue;
            fs::path pdir = it->path().parent_path();
            std::string rel = fs::relative(pdir, root, ec).generic_string();
            if (ec || rel.empty()) continue;
            PortEntry e;
            e.id = extract_yaml_scalar(txt, "port");
            if (e.id.empty()) e.id = rel;
            e.version = extract_yaml_scalar(txt, "version");
            e.description = extract_yaml_scalar(txt, "description");
            e.dir = pdir;
            out.push_back(std::move(e));
        }
    }
    std::sort(out.begin(), out.end(), [](const PortEntry& a, const PortEntry& b) { return a.id < b.id; });
    return out;
}

static void send_http(sock_t c, int code, const char* status, const std::string& contentType,
                      const std::string& body, const std::string& etag = "") {
    std::ostringstream oss;
    oss << "HTTP/1.1 " << code << " " << status << "\r\n"
        << "Content-Type: " << contentType << "\r\n"
        << "Content-Length: " << body.size() << "\r\n"
        << "Connection: close\r\n";
    if (!etag.empty()) oss << "ETag: \"" << etag << "\"\r\n";
    oss << "\r\n" << body;
    std::string resp = oss.str();
    size_t sent = 0;
    while (sent < resp.size()) {
        auto n = send(c, resp.data() + sent, int(resp.size() - sent), 0);
        if (n <= 0) break;
        sent += size_t(n);
    }
}

static void handle_client(sock_t c, const fs::path& canonRoot) {
    char buf[8192];
    int n = recv(c, buf, sizeof(buf) - 1, 0);
    if (n <= 0) return;
    buf[n] = '\0';
    std::string req(buf, size_t(n));

    std::istringstream iss(req);
    std::string method, target, httpVer;
    iss >> method >> target >> httpVer;
    if (method != "GET") {
        send_http(c, 405, "Method Not Allowed", "application/json", "{\"error\":\"method_not_allowed\"}");
        return;
    }

    std::string ifNoneMatch;
    std::string hdrLine;
    while (std::getline(iss, hdrLine)) {
        if (hdrLine.rfind("If-None-Match:", 0) == 0 || hdrLine.rfind("if-none-match:", 0) == 0) {
            ifNoneMatch = hdrLine.substr(14);
            size_t b = ifNoneMatch.find_first_not_of(" \t\"");
            size_t e = ifNoneMatch.find_last_not_of(" \t\r\n\"");
            if (b != std::string::npos) ifNoneMatch = ifNoneMatch.substr(b, e - b + 1);
        }
    }

    std::string path = target;
    std::string query;
    auto qpos = target.find('?');
    if (qpos != std::string::npos) {
        path = target.substr(0, qpos);
        query = target.substr(qpos + 1);
    }

    if (path == "/v1/registry") {
        std::string body = "{\"protocol\":\"gcpkg-registry-v1\",\"server\":\"plugins/registry/http-server\",\"version\":\"1.0.0\"}";
        send_http(c, 200, "OK", "application/json", body, sha256_bytes(body).substr(0, 16));
        return;
    }

    if (path == "/v1/ports" || path == "/v1/search") {
        std::string q;
        if (path == "/v1/search" && query.rfind("q=", 0) == 0) q = query.substr(2);
        std::string ql = q;
        std::transform(ql.begin(), ql.end(), ql.begin(), [](unsigned char ch){ return char(std::tolower(ch)); });
        auto ports = scan_ports(canonRoot);
        std::ostringstream oss;
        oss << "{\"ports\":[";
        bool first = true;
        for (const auto& p : ports) {
            if (!ql.empty()) {
                std::string hay = p.id + " " + p.description;
                std::transform(hay.begin(), hay.end(), hay.begin(), [](unsigned char ch){ return char(std::tolower(ch)); });
                if (hay.find(ql) == std::string::npos) continue;
            }
            if (!first) oss << ",";
            first = false;
            oss << "{\"id\":\"" << json_esc(p.id) << "\",\"version\":\"" << json_esc(p.version)
                << "\",\"description\":\"" << json_esc(p.description) << "\"}";
        }
        oss << "]}";
        std::string body = oss.str();
        std::string etag = sha256_bytes(body).substr(0, 16);
        if (!ifNoneMatch.empty() && ifNoneMatch == etag) {
            send_http(c, 304, "Not Modified", "application/json", "", etag);
            return;
        }
        send_http(c, 200, "OK", "application/json", body, etag);
        return;
    }

    if (path.rfind("/v1/ports/", 0) == 0) {
        std::string pid = path.substr(10);
        if (!is_safe_rel(pid)) {
            send_http(c, 403, "Forbidden", "application/json", "{\"error\":\"path_traversal\"}");
            return;
        }
        fs::path pdir = canonRoot / pid;
        if (!is_inside_root(pdir, canonRoot) || !fs::is_regular_file(pdir / "features.yaml")) {
            send_http(c, 404, "Not Found", "application/json", "{\"error\":\"port_not_found\"}");
            return;
        }
        std::string featTxt;
        read_file_bytes(pdir / "features.yaml", featTxt);
        std::string portVer = extract_yaml_scalar(featTxt, "version");

        // Parse optional `?version=<ver>` query parameter (returns 404 version_not_found if mismatched)
        std::string reqVer;
        if (!query.empty()) {
            std::istringstream qss(query);
            std::string kv;
            while (std::getline(qss, kv, '&')) {
                if (kv.rfind("version=", 0) == 0) {
                    reqVer = kv.substr(8);
                    break;
                }
            }
        }
        if (!reqVer.empty() && reqVer != portVer) {
            // Also check if `reqVer` appears as a key under `versions:` block in features.yaml
            bool foundVer = false;
            std::istringstream fss(featTxt);
            std::string fline;
            bool inVers = false;
            while (std::getline(fss, fline)) {
                if (fline.rfind("versions:", 0) == 0) { inVers = true; continue; }
                if (inVers) {
                    if (!fline.empty() && fline[0] != ' ' && fline[0] != '\t' && fline[0] != '#') break;
                    size_t b = fline.find_first_not_of(" \t");
                    if (b != std::string::npos) {
                        std::string k = fline.substr(b);
                        auto colon = k.find(':');
                        if (colon != std::string::npos) {
                            k = k.substr(0, colon);
                            if (k.size() >= 2 && ((k.front() == '"' && k.back() == '"') || (k.front() == '\'' && k.back() == '\''))) {
                                k = k.substr(1, k.size() - 2);
                            }
                            if (k == reqVer) { foundVer = true; break; }
                        }
                    }
                }
            }
            if (!foundVer) {
                send_http(c, 404, "Not Found", "application/json", "{\"error\":\"version_not_found\"}");
                return;
            }
            portVer = reqVer;
        }

        struct FileRec {
            std::string rel;     // path relative to portDir (or canonRoot for family_files)
            std::string fullRel; // canonical path relative to canonRoot for §9.4 DefinitionDigest
            std::string sha;
            bool exec = false;
        };
        std::vector<FileRec> portFiles;
        std::vector<FileRec> famFiles;
        std::error_code ec;
        for (const auto& ent : fs::recursive_directory_iterator(pdir, ec)) {
            if (!ent.is_regular_file()) continue;
            std::string rel = fs::relative(ent.path(), pdir, ec).generic_string();
            if (ec || rel.empty()) continue;
            std::string data;
            if (!read_file_bytes(ent.path(), data)) continue;
            auto perms = ent.status(ec).permissions();
            bool isExec = !ec && ((perms & fs::perms::owner_exec) != fs::perms::none);
            portFiles.push_back({ rel, pid + "/" + rel, sha256_bytes(data), isExec });
        }
        std::sort(portFiles.begin(), portFiles.end(), [](const FileRec& a, const FileRec& b){ return a.rel < b.rel; });

        // Discover true ancestor `_common.lua` & `platform_macros.yaml`
        fs::path anc = pdir.parent_path();
        while (is_inside_root(anc, canonRoot) && anc != canonRoot) {
            for (const char* fname : { "_common.lua", "platform_macros.yaml" }) {
                fs::path cand = anc / fname;
                if (fs::is_regular_file(cand)) {
                    std::string data;
                    if (read_file_bytes(cand, data)) {
                        std::string rel = fs::relative(cand, canonRoot, ec).generic_string();
                        auto perms = fs::status(cand, ec).permissions();
                        bool isExec = !ec && ((perms & fs::perms::owner_exec) != fs::perms::none);
                        famFiles.push_back({ rel, rel, sha256_bytes(data), isExec });
                    }
                }
            }
            anc = anc.parent_path();
        }
        std::sort(famFiles.begin(), famFiles.end(), [](const FileRec& a, const FileRec& b){ return a.rel < b.rel; });

        std::ostringstream filesJson, famJson;
        filesJson << "[";
        for (size_t i = 0; i < portFiles.size(); ++i) {
            if (i > 0) filesJson << ",";
            filesJson << "{\"path\":\"" << json_esc(portFiles[i].rel) << "\",\"sha256\":\"" << portFiles[i].sha
                      << "\",\"executable\":" << (portFiles[i].exec ? "true" : "false") << "}";
        }
        filesJson << "]";

        famJson << "[";
        for (size_t i = 0; i < famFiles.size(); ++i) {
            if (i > 0) famJson << ",";
            famJson << "{\"path\":\"" << json_esc(famFiles[i].rel) << "\",\"sha256\":\"" << famFiles[i].sha
                    << "\",\"executable\":" << (famFiles[i].exec ? "true" : "false") << "}";
        }
        famJson << "]";

        // Frozen §9.4 `canonical_encode_v1("gcpkg.definition.v1", { schema=2, id=pid, ver=portVer, files=... })`
        auto enc_str = [](const std::string& s) {
            return "S" + std::to_string(s.size()) + ":" + s + ";";
        };
        std::vector<FileRec> allDefFiles = portFiles;
        allDefFiles.insert(allDefFiles.end(), famFiles.begin(), famFiles.end());
        std::sort(allDefFiles.begin(), allDefFiles.end(), [](const FileRec& a, const FileRec& b){ return a.fullRel < b.fullRel; });
        std::ostringstream canon;
        canon << enc_str("gcpkg.definition.v1") << "M4{";
        canon << enc_str("files") << "A" << allDefFiles.size() << "[";
        for (const auto& f : allDefFiles) {
            canon << "A4[" << enc_str(f.fullRel) << enc_str("file") << (f.exec ? "B1;" : "B0;") << enc_str(f.sha) << "]";
        }
        canon << "]";
        canon << enc_str("id") << enc_str(pid);
        canon << enc_str("schema") << "I2;";
        canon << enc_str("ver") << enc_str(portVer);
        canon << "}";
        std::string defSha = sha256_bytes(canon.str());
        std::ostringstream oss;
        oss << "{\"id\":\"" << json_esc(pid) << "\",\"version\":\"" << json_esc(portVer)
            << "\",\"definition_sha256\":\"" << defSha
            << "\",\"files\":" << filesJson.str() << ",\"family_files\":" << famJson.str() << "}";
        std::string body = oss.str();
        send_http(c, 200, "OK", "application/json", body, defSha.substr(0, 16));
        return;
    }

    if (path.rfind("/v1/files/", 0) == 0) {
        std::string rel = path.substr(10);
        if (!is_safe_rel(rel)) {
            send_http(c, 403, "Forbidden", "application/json", "{\"error\":\"path_traversal\"}");
            return;
        }
        fs::path fpath = canonRoot / rel;
        if (!is_inside_root(fpath, canonRoot) || !fs::is_regular_file(fpath)) {
            send_http(c, 404, "Not Found", "application/json", "{\"error\":\"file_not_found\"}");
            return;
        }
        std::string data;
        if (!read_file_bytes(fpath, data)) {
            send_http(c, 500, "Internal Server Error", "application/json", "{\"error\":\"read_failed\"}");
            return;
        }
        std::string etag = sha256_bytes(data).substr(0, 16);
        if (!ifNoneMatch.empty() && ifNoneMatch == etag) {
            send_http(c, 304, "Not Modified", "application/octet-stream", "", etag);
            return;
        }
        send_http(c, 200, "OK", "application/octet-stream", data, etag);
        return;
    }

    send_http(c, 404, "Not Found", "application/json", "{\"error\":\"not_found\"}");
}

int main(int argc, char** argv) {
    std::string host = "127.0.0.1";
    int port = 18080;
    std::string rootArg = ".";
    for (int i = 1; i + 1 < argc; ++i) {
        std::string a = argv[i];
        if (a == "--host") host = argv[++i];
        else if (a == "--port") port = std::atoi(argv[++i]);
        else if (a == "--root") rootArg = argv[++i];
    }

    std::signal(SIGINT, on_signal);
    std::signal(SIGTERM, on_signal);

#ifdef _WIN32
    WSADATA wsa{};
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) return 1;
#endif

    std::error_code ec;
    fs::path canonRoot = fs::weakly_canonical(fs::path(rootArg), ec);
    if (ec || !fs::is_directory(canonRoot)) {
        std::cerr << "gcpkg-registry-server: invalid root directory: " << rootArg << "\n";
        return 1;
    }

    sock_t srv = socket(AF_INET, SOCK_STREAM, 0);
    if (srv == INVALID_SOCK) return 1;
    int yes = 1;
    setsockopt(srv, SOL_SOCKET, SO_REUSEADDR, reinterpret_cast<const char*>(&yes), sizeof(yes));

    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(uint16_t(port));
    inet_pton(AF_INET, host.c_str(), &addr.sin_addr);

    if (bind(srv, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0 || listen(srv, 64) != 0) {
        std::cerr << "gcpkg-registry-server: bind/listen failed on " << host << ":" << port << "\n";
        close_sock(srv);
        return 1;
    }
    std::cout << "gcpkg-registry-server listening on http://" << host << ":" << port
              << " root=" << canonRoot.generic_string() << std::endl;

    while (!g_stop.load(std::memory_order_relaxed)) {
#ifdef _WIN32
        fd_set rfds;
        FD_ZERO(&rfds);
        FD_SET(srv, &rfds);
        timeval tv{0, 25000}; // 25ms tick -> <50ms shutdown latency
        int rc = select(0, &rfds, nullptr, nullptr, &tv);
#else
        pollfd pfd{srv, POLLIN, 0};
        int rc = poll(&pfd, 1, 25); // 25ms tick -> <50ms shutdown latency
#endif
        if (rc <= 0) continue;
        sock_t cli = accept(srv, nullptr, nullptr);
        if (cli != INVALID_SOCK) {
            handle_client(cli, canonRoot);
            close_sock(cli);
        }
    }

    close_sock(srv);
#ifdef _WIN32
    WSACleanup();
#endif
    return 0;
}
