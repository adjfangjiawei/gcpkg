#include "FastJson.h"
#include "Sha256.h"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cinttypes>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <string>
#include <unordered_set>
#include <utility>
#include <vector>

namespace gcpkg {

static int kJsonNullSentinel = 0;
static int kJsonArrayMtKey = 0;

bool isValidUtf8(const char* data, std::size_t len) {
    const auto* s = reinterpret_cast<const unsigned char*>(data);
    std::size_t i = 0;
    while (i < len) {
        unsigned char c = s[i];
        if (c <= 0x7F) {
            ++i;
        } else if (c >= 0xC2 && c <= 0xDF) {
            if (i + 1 >= len) return false;
            unsigned char c1 = s[i + 1];
            if ((c1 & 0xC0) != 0x80) return false;
            i += 2;
        } else if (c >= 0xE0 && c <= 0xEF) {
            if (i + 2 >= len) return false;
            unsigned char c1 = s[i + 1], c2 = s[i + 2];
            if ((c1 & 0xC0) != 0x80 || (c2 & 0xC0) != 0x80) return false;
            if (c == 0xE0 && c1 < 0xA0) return false;  // overlong
            if (c == 0xED && c1 >= 0xA0) return false; // UTF-16 surrogate
            i += 3;
        } else if (c >= 0xF0 && c <= 0xF4) {
            if (i + 3 >= len) return false;
            unsigned char c1 = s[i + 1], c2 = s[i + 2], c3 = s[i + 3];
            if ((c1 & 0xC0) != 0x80 || (c2 & 0xC0) != 0x80 || (c3 & 0xC0) != 0x80) return false;
            if (c == 0xF0 && c1 < 0x90) return false;  // overlong
            if (c == 0xF4 && c1 > 0x8F) return false;  // > U+10FFFF
            i += 4;
        } else {
            return false;
        }
    }
    return true;
}

void pushJsonNull(lua_State* L) {
    lua_pushlightuserdata(L, &kJsonNullSentinel);
}

bool isJsonNull(lua_State* L, int idx) {
    return lua_type(L, idx) == LUA_TLIGHTUSERDATA &&
           lua_touserdata(L, idx) == static_cast<void*>(&kJsonNullSentinel);
}

static void pushArrayMt(lua_State* L) {
    lua_pushlightuserdata(L, &kJsonArrayMtKey);
    lua_rawget(L, LUA_REGISTRYINDEX);
    if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        lua_createtable(L, 0, 1);
        lua_pushliteral(L, "gcpkg.array");
        lua_setfield(L, -2, "__gcpkg_type");
        lua_pushlightuserdata(L, &kJsonArrayMtKey);
        lua_pushvalue(L, -2);
        lua_rawset(L, LUA_REGISTRYINDEX);
    }
}

void markAsArray(lua_State* L, int tableIdx) {
    tableIdx = lua_absindex(L, tableIdx);
    pushArrayMt(L);
    lua_setmetatable(L, tableIdx);
}

bool isMarkedArray(lua_State* L, int tableIdx) {
    if (!lua_istable(L, tableIdx)) return false;
    if (!lua_getmetatable(L, tableIdx)) return false;
    pushArrayMt(L);
    bool eq = lua_rawequal(L, -1, -2) != 0;
    lua_pop(L, 2);
    return eq;
}

namespace {

void appendEscaped(std::string& out, const char* s, std::size_t len) {
    out.push_back('"');
    char buf[8];
    for (std::size_t i = 0; i < len; ++i) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    out.push_back('"');
}

void appendIndent(std::string& out, int depth) {
    out.append(static_cast<std::size_t>(depth * 2), ' ');
}

bool encodeValue(lua_State* L, int idx, bool pretty, int depth, std::string& out,
                 std::string& err) {
    if (depth > 128) {
        err = "json.encode: nesting depth exceeded";
        return false;
    }
    if (!lua_checkstack(L, 8)) {
        err = "json.encode: Lua stack overflow";
        return false;
    }
    idx = lua_absindex(L, idx);
    if (isJsonNull(L, idx)) {
        out += "null";
        return true;
    }
    int t = lua_type(L, idx);
    switch (t) {
        case LUA_TNIL:
            out += "null";
            return true;
        case LUA_TBOOLEAN:
            out += lua_toboolean(L, idx) ? "true" : "false";
            return true;
        case LUA_TNUMBER:
            if (lua_isinteger(L, idx)) {
                out += std::to_string(lua_tointeger(L, idx));
            } else {
                double d = lua_tonumber(L, idx);
                if (!std::isfinite(d)) {
                    err = "json.encode: non-finite number (NaN/Inf) is forbidden";
                    return false;
                }
                if (d == 0.0) d = 0.0;  // normalize -0.0 -> 0.0
                char buf[64];
                std::snprintf(buf, sizeof(buf), "%.17g", d);
                out += buf;
                // Preserve Lua float vs integer distinction across JSON round-trip (e.g. 1.0 -> "1.0").
                if (std::strchr(buf, '.') == nullptr && std::strchr(buf, 'e') == nullptr &&
                    std::strchr(buf, 'E') == nullptr) {
                    out += ".0";
                }
            }
            return true;
        case LUA_TSTRING: {
            std::size_t len = 0;
            const char* s = lua_tolstring(L, idx, &len);
            if (!isValidUtf8(s, len)) {
                err = "json.encode: invalid UTF-8 string";
                return false;
            }
            appendEscaped(out, s, len);
            return true;
        }
        case LUA_TTABLE: {
            // Determine whether table is a dense 1..N array (or explicitly tagged empty array).
            bool taggedArr = isMarkedArray(L, idx);
            lua_Integer maxIdx = 0;
            std::size_t count = 0;
            bool isArray = true;
            lua_pushnil(L);
            while (lua_next(L, idx) != 0) {
                ++count;
                if (isArray) {
                    if (lua_type(L, -2) == LUA_TNUMBER && lua_isinteger(L, -2)) {
                        lua_Integer k = lua_tointeger(L, -2);
                        if (k >= 1) {
                            if (k > maxIdx) maxIdx = k;
                        } else {
                            isArray = false;
                        }
                    } else {
                        isArray = false;
                    }
                }
                lua_pop(L, 1);
            }
            if (count == 0) {
                out += taggedArr ? "[]" : "{}";
                return true;
            }
            if (isArray && static_cast<std::size_t>(maxIdx) == count) {
                out.push_back('[');
                for (lua_Integer i = 1; i <= maxIdx; ++i) {
                    if (i > 1) out.push_back(',');
                    if (pretty) {
                        out.push_back('\n');
                        appendIndent(out, depth + 1);
                    }
                    lua_rawgeti(L, idx, i);
                    bool ok = encodeValue(L, -1, pretty, depth + 1, out, err);
                    lua_pop(L, 1);
                    if (!ok) return false;
                }
                if (pretty) {
                    out.push_back('\n');
                    appendIndent(out, depth);
                }
                out.push_back(']');
                return true;
            }

            // Object: collect (keyStr, rawKeyRef) pairs sorted deterministically.
            struct Entry {
                std::string keyStr;
                bool isInt = false;
                lua_Integer intKey = 0;
                double numKey = 0;
                bool isNum = false;
            };
            std::vector<Entry> entries;
            entries.reserve(count);
            lua_pushnil(L);
            while (lua_next(L, idx) != 0) {
                Entry e;
                int kt = lua_type(L, -2);
                if (kt == LUA_TSTRING) {
                    std::size_t klen = 0;
                    const char* ks = lua_tolstring(L, -2, &klen);
                    e.keyStr.assign(ks, klen);
                    entries.push_back(std::move(e));
                } else if (kt == LUA_TNUMBER) {
                    if (lua_isinteger(L, -2)) {
                        e.isInt = true;
                        e.intKey = lua_tointeger(L, -2);
                        e.keyStr = std::to_string(e.intKey);
                    } else {
                        e.isNum = true;
                        e.numKey = lua_tonumber(L, -2);
                        char buf[64];
                        std::snprintf(buf, sizeof(buf), "%.17g", e.numKey);
                        e.keyStr = buf;
                    }
                    entries.push_back(std::move(e));
                }
                lua_pop(L, 1);
            }
            std::sort(entries.begin(), entries.end(),
                      [](const Entry& a, const Entry& b) { return a.keyStr < b.keyStr; });
            for (std::size_t i = 1; i < entries.size(); ++i) {
                if (entries[i].keyStr == entries[i - 1].keyStr) {
                    err = "json.encode: duplicate stringified object key '" + entries[i].keyStr + "'";
                    return false;
                }
            }

            out.push_back('{');
            for (std::size_t i = 0; i < entries.size(); ++i) {
                if (i > 0) out.push_back(',');
                if (pretty) {
                    out.push_back('\n');
                    appendIndent(out, depth + 1);
                }
                appendEscaped(out, entries[i].keyStr.data(), entries[i].keyStr.size());
                out += pretty ? ": " : ":";
                if (entries[i].isInt) {
                    lua_pushinteger(L, entries[i].intKey);
                } else if (entries[i].isNum) {
                    lua_pushnumber(L, entries[i].numKey);
                } else {
                    lua_pushlstring(L, entries[i].keyStr.data(), entries[i].keyStr.size());
                }
                lua_rawget(L, idx);
                bool ok = encodeValue(L, -1, pretty, depth + 1, out, err);
                lua_pop(L, 1);
                if (!ok) return false;
            }
            if (pretty && !entries.empty()) {
                out.push_back('\n');
                appendIndent(out, depth);
            }
            out.push_back('}');
            return true;
        }
        default: {
            const char* tn = luaL_typename(L, idx);
            std::string s = tn ? tn : "unknown";
            appendEscaped(out, s.data(), s.size());
            return true;
        }
    }
}

class JsonParser {
public:
    JsonParser(lua_State* L, const char* data, std::size_t len, bool preserveNull = false)
        : L_(L), data_(data), len_(len), pos_(0), preserveNull_(preserveNull) {}

    bool parseRoot() {
        if (!isValidUtf8(data_, len_)) {
            return fail("invalid UTF-8 input");
        }
        skipWs();
        if (!parseValue(0, false)) return false;
        skipWs();
        if (pos_ != len_) {
            return fail("trailing characters after JSON value");
        }
        return true;
    }

    const std::string& error() const { return err_; }

private:
    lua_State* L_;
    const char* data_;
    std::size_t len_;
    std::size_t pos_;
    bool preserveNull_;
    std::string err_;

    bool fail(const char* msg) {
        if (err_.empty()) {
            err_ = "json.decode error at byte " + std::to_string(pos_ + 1) + ": " + msg;
        }
        return false;
    }

    void skipWs() {
        while (pos_ < len_) {
            char c = data_[pos_];
            if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
                ++pos_;
            } else {
                break;
            }
        }
    }

    static void appendUtf8(std::string& out, unsigned int cp) {
        if (cp <= 0x7F) {
            out.push_back(static_cast<char>(cp));
        } else if (cp <= 0x7FF) {
            out.push_back(static_cast<char>(0xC0 | ((cp >> 6) & 0x1F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp <= 0xFFFF) {
            out.push_back(static_cast<char>(0xE0 | ((cp >> 12) & 0x0F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | ((cp >> 18) & 0x07)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }

    bool parseHex4(unsigned int& out) {
        if (pos_ + 4 > len_) return fail("truncated \\u escape");
        unsigned int v = 0;
        for (int i = 0; i < 4; ++i) {
            char c = data_[pos_++];
            v <<= 4;
            if (c >= '0' && c <= '9') v |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') v |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') v |= static_cast<unsigned int>(c - 'A' + 10);
            else return fail("invalid hex digit in \\u escape");
        }
        out = v;
        return true;
    }

    bool parseString(std::string& out) {
        if (pos_ >= len_ || data_[pos_] != '"') return fail("expected '\"'");
        ++pos_;
        out.clear();
        std::size_t chunkStart = pos_;
        while (pos_ < len_) {
            unsigned char c = static_cast<unsigned char>(data_[pos_]);
            if (c == '"') {
                if (pos_ > chunkStart) out.append(data_ + chunkStart, pos_ - chunkStart);
                ++pos_;
                return true;
            }
            if (c == '\\') {
                if (pos_ > chunkStart) out.append(data_ + chunkStart, pos_ - chunkStart);
                ++pos_;
                if (pos_ >= len_) return fail("unterminated string escape");
                char esc = data_[pos_++];
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        unsigned int cp = 0;
                        if (!parseHex4(cp)) return false;
                        if (cp >= 0xD800 && cp <= 0xDBFF && pos_ + 2 <= len_ &&
                            data_[pos_] == '\\' && data_[pos_ + 1] == 'u') {
                            std::size_t savedPos = pos_;
                            pos_ += 2;
                            unsigned int low = 0;
                            if (parseHex4(low) && low >= 0xDC00 && low <= 0xDFFF) {
                                cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                            } else {
                                // Not a valid low surrogate pair: rewind so the following escape is parsed normally.
                                err_.clear();
                                pos_ = savedPos;
                                cp = 0xFFFD;
                            }
                        } else if (cp >= 0xD800 && cp <= 0xDFFF) {
                            // Lone surrogate is invalid UTF-8; emit U+FFFD replacement character.
                            cp = 0xFFFD;
                        }
                        appendUtf8(out, cp);
                        break;
                    }
                    default: return fail("invalid escape character");
                }
                chunkStart = pos_;
            } else if (c < 0x20) {
                return fail("unescaped control character in string");
            } else {
                ++pos_;
            }
        }
        return fail("unterminated string");
    }

    bool parseNumber() {
        std::size_t start = pos_;
        bool isFloat = false;
        if (pos_ < len_ && data_[pos_] == '-') ++pos_;
        if (pos_ >= len_) return fail("invalid number");
        if (data_[pos_] == '0') {
            ++pos_;
        } else if (data_[pos_] >= '1' && data_[pos_] <= '9') {
            while (pos_ < len_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
        } else {
            return fail("invalid number");
        }
        if (pos_ < len_ && data_[pos_] == '.') {
            isFloat = true;
            ++pos_;
            if (pos_ >= len_ || data_[pos_] < '0' || data_[pos_] > '9') return fail("invalid fraction");
            while (pos_ < len_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
        }
        if (pos_ < len_ && (data_[pos_] == 'e' || data_[pos_] == 'E')) {
            isFloat = true;
            ++pos_;
            if (pos_ < len_ && (data_[pos_] == '+' || data_[pos_] == '-')) ++pos_;
            if (pos_ >= len_ || data_[pos_] < '0' || data_[pos_] > '9') return fail("invalid exponent");
            while (pos_ < len_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
        }
        std::string numStr(data_ + start, pos_ - start);
        if (!isFloat) {
            char* end = nullptr;
            errno = 0;
            long long iv = std::strtoll(numStr.c_str(), &end, 10);
            if (errno == 0 && end && *end == '\0' &&
                iv >= static_cast<long long>(std::numeric_limits<lua_Integer>::min()) &&
                iv <= static_cast<long long>(std::numeric_limits<lua_Integer>::max())) {
                lua_pushinteger(L_, static_cast<lua_Integer>(iv));
                return true;
            }
        }
        char* end = nullptr;
        errno = 0;
        double dv = std::strtod(numStr.c_str(), &end);
        if (!end || *end != '\0' || !std::isfinite(dv)) return fail("invalid or out-of-range number");
        lua_pushnumber(L_, dv);
        return true;
    }

    bool parseArray(int depth) {
        ++pos_;  // '['
        lua_newtable(L_);
        markAsArray(L_, -1);
        skipWs();
        if (pos_ < len_ && data_[pos_] == ']') {
            ++pos_;
            return true;
        }
        lua_Integer idx = 1;
        while (true) {
            skipWs();
            if (!parseValue(depth + 1, true)) {
                lua_pop(L_, 1);
                return false;
            }
            lua_rawseti(L_, -2, idx++);
            skipWs();
            if (pos_ >= len_) {
                lua_pop(L_, 1);
                return fail("unterminated array");
            }
            if (data_[pos_] == ']') {
                ++pos_;
                return true;
            }
            if (data_[pos_] != ',') {
                lua_pop(L_, 1);
                return fail("expected ',' or ']' in array");
            }
            ++pos_;
        }
    }

    bool parseObject(int depth) {
        ++pos_;  // '{'
        lua_newtable(L_);
        skipWs();
        if (pos_ < len_ && data_[pos_] == '}') {
            ++pos_;
            return true;
        }
        std::string key;
        std::unordered_set<std::string> seenKeys;
        while (true) {
            skipWs();
            if (!parseString(key)) {
                lua_pop(L_, 1);
                return false;
            }
            if (!seenKeys.insert(key).second) {
                lua_pop(L_, 1);
                err_ = "json.decode error at byte " + std::to_string(pos_ + 1) +
                       ": duplicate key '" + key + "' in JSON object";
                return false;
            }
            skipWs();
            if (pos_ >= len_ || data_[pos_] != ':') {
                lua_pop(L_, 1);
                return fail("expected ':' after object key");
            }
            ++pos_;
            skipWs();
            lua_pushlstring(L_, key.data(), key.size());
            if (!parseValue(depth + 1, false)) {
                lua_pop(L_, 2);
                return false;
            }
            lua_rawset(L_, -3);
            skipWs();
            if (pos_ >= len_) {
                lua_pop(L_, 1);
                return fail("unterminated object");
            }
            if (data_[pos_] == '}') {
                ++pos_;
                return true;
            }
            if (data_[pos_] != ',') {
                lua_pop(L_, 1);
                return fail("expected ',' or '}' in object");
            }
            ++pos_;
        }
    }

    bool parseValue(int depth, bool inArray) {
        if (depth > 128) return fail("nesting depth exceeded");
        if (pos_ >= len_) return fail("unexpected end of JSON");
        if (!lua_checkstack(L_, 8)) return fail("Lua stack overflow");
        char c = data_[pos_];
        if (c == '"') {
            std::string s;
            if (!parseString(s)) return false;
            lua_pushlstring(L_, s.data(), s.size());
            return true;
        } else if (c == '{') {
            return parseObject(depth);
        } else if (c == '[') {
            return parseArray(depth);
        } else if (c == 't' && pos_ + 4 <= len_ && std::memcmp(data_ + pos_, "true", 4) == 0) {
            pos_ += 4;
            lua_pushboolean(L_, 1);
            return true;
        } else if (c == 'f' && pos_ + 5 <= len_ && std::memcmp(data_ + pos_, "false", 5) == 0) {
            pos_ += 5;
            lua_pushboolean(L_, 0);
            return true;
        } else if (c == 'n' && pos_ + 4 <= len_ && std::memcmp(data_ + pos_, "null", 4) == 0) {
            pos_ += 4;
            if (inArray || preserveNull_) pushJsonNull(L_);
            else lua_pushnil(L_);
            return true;
        } else if (c == '-' || (c >= '0' && c <= '9')) {
            return parseNumber();
        } else {
            return fail("unexpected token");
        }
    }
};

// §9.4 deterministic canonical_encode_v1 encoder
bool canonicalEncodeV1(lua_State* L, int idx, int depth, std::string& out, std::string& err) {
    if (depth > 128) {
        err = "canonical_encode_v1: nesting depth exceeded";
        return false;
    }
    if (!lua_checkstack(L, 8)) {
        err = "canonical_encode_v1: Lua stack overflow";
        return false;
    }
    idx = lua_absindex(L, idx);
    if (isJsonNull(L, idx)) {
        out += "N;";
        return true;
    }
    int t = lua_type(L, idx);
    switch (t) {
        case LUA_TNIL:
            out += "N;";
            return true;
        case LUA_TBOOLEAN:
            out += lua_toboolean(L, idx) ? "B1;" : "B0;";
            return true;
        case LUA_TNUMBER:
            if (lua_isinteger(L, idx)) {
                out.push_back('I');
                out += std::to_string(static_cast<int64_t>(lua_tointeger(L, idx)));
                out.push_back(';');
                return true;
            } else {
                double d = lua_tonumber(L, idx);
                if (!std::isfinite(d)) {
                    err = "canonical_encode_v1: non-finite float (NaN/Inf) is forbidden";
                    return false;
                }
                if (d == 0.0) d = 0.0;  // canonicalize -0.0 to +0.0
                uint64_t bits = 0;
                static_assert(sizeof(double) == sizeof(uint64_t), "IEEE-754 double must be 64-bit");
                std::memcpy(&bits, &d, sizeof(bits));
                char buf[24];
                std::snprintf(buf, sizeof(buf), "F%016" PRIx64 ";", bits);
                out += buf;
                return true;
            }
        case LUA_TSTRING: {
            std::size_t len = 0;
            const char* s = lua_tolstring(L, idx, &len);
            if (!isValidUtf8(s, len)) {
                err = "canonical_encode_v1: invalid UTF-8 string";
                return false;
            }
            out.push_back('S');
            out += std::to_string(len);
            out.push_back(':');
            out.append(s, len);
            out.push_back(';');
            return true;
        }
        case LUA_TTABLE: {
            bool taggedArr = isMarkedArray(L, idx);
            lua_Integer maxIdx = 0;
            std::size_t count = 0;
            bool isArray = true;
            lua_pushnil(L);
            while (lua_next(L, idx) != 0) {
                ++count;
                if (isArray) {
                    if (lua_type(L, -2) == LUA_TNUMBER && lua_isinteger(L, -2)) {
                        lua_Integer k = lua_tointeger(L, -2);
                        if (k >= 1) {
                            if (k > maxIdx) maxIdx = k;
                        } else {
                            isArray = false;
                        }
                    } else {
                        isArray = false;
                    }
                }
                lua_pop(L, 1);
            }
            if (count == 0) {
                out += taggedArr ? "A0[]" : "M0{}";
                return true;
            }
            if (isArray && static_cast<std::size_t>(maxIdx) == count) {
                out.push_back('A');
                out += std::to_string(maxIdx);
                out.push_back('[');
                for (lua_Integer i = 1; i <= maxIdx; ++i) {
                    lua_rawgeti(L, idx, i);
                    bool ok = canonicalEncodeV1(L, -1, depth + 1, out, err);
                    lua_pop(L, 1);
                    if (!ok) return false;
                }
                out.push_back(']');
                return true;
            }
            if (taggedArr) {
                err = "canonical_encode_v1: array table contains non-dense or non-integer keys";
                return false;
            }
            std::vector<std::string> keys;
            keys.reserve(count);
            lua_pushnil(L);
            while (lua_next(L, idx) != 0) {
                if (lua_type(L, -2) != LUA_TSTRING) {
                    lua_pop(L, 2);
                    err = "canonical_encode_v1: map keys must be UTF-8 strings";
                    return false;
                }
                std::size_t klen = 0;
                const char* ks = lua_tolstring(L, -2, &klen);
                if (!isValidUtf8(ks, klen)) {
                    lua_pop(L, 2);
                    err = "canonical_encode_v1: invalid UTF-8 map key";
                    return false;
                }
                keys.emplace_back(ks, klen);
                lua_pop(L, 1);
            }
            std::sort(keys.begin(), keys.end());
            out.push_back('M');
            out += std::to_string(keys.size());
            out.push_back('{');
            for (const auto& k : keys) {
                out.push_back('S');
                out += std::to_string(k.size());
                out.push_back(':');
                out.append(k.data(), k.size());
                out.push_back(';');
                lua_pushlstring(L, k.data(), k.size());
                lua_rawget(L, idx);
                bool ok = canonicalEncodeV1(L, -1, depth + 1, out, err);
                lua_pop(L, 1);
                if (!ok) return false;
            }
            out.push_back('}');
            return true;
        }
        default:
            err = std::string("canonical_encode_v1: unsupported Lua type '") + luaL_typename(L, idx) + "'";
            return false;
    }
}

}  // namespace

int l_json_empty_array(lua_State* L) {
    if (lua_istable(L, 1)) {
        markAsArray(L, 1);
        lua_pushvalue(L, 1);
        return 1;
    }
    lua_newtable(L);
    markAsArray(L, -1);
    return 1;
}

int l_canonical_encode_v1(lua_State* L) {
    char errBuf[256] = {0};
    bool ok = false;
    {
        std::string out;
        std::string err;
        out.reserve(256);
        ok = canonicalEncodeV1(L, 1, 0, out, err);
        if (ok) {
            lua_pushlstring(L, out.data(), out.size());
        } else {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
        }
    }
    if (!ok) return luaL_error(L, "%s", errBuf);
    return 1;
}

int l_canonical_hash_v1(lua_State* L) {
    std::size_t dlen = 0;
    const char* domain = luaL_checklstring(L, 1, &dlen);
    char errBuf[256] = {0};
    bool ok = false;
    {
        if (!isValidUtf8(domain, dlen)) {
            std::snprintf(errBuf, sizeof(errBuf), "canonical_hash_v1: invalid UTF-8 domain");
        } else {
            std::string buf;
            std::string err;
            buf.reserve(dlen + 256);
            buf.push_back('S');
            buf += std::to_string(dlen);
            buf.push_back(':');
            buf.append(domain, dlen);
            buf.push_back(';');
            ok = canonicalEncodeV1(L, 2, 0, buf, err);
            if (ok) {
                std::string hex = Sha256::hashString(buf.data(), buf.size());
                lua_pushlstring(L, hex.data(), hex.size());
            } else {
                std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
            }
        }
    }
    if (!ok) return luaL_error(L, "%s", errBuf);
    return 1;
}

int l_json_encode(lua_State* L) {
    bool pretty = lua_toboolean(L, 2) != 0;
    char errBuf[256] = {0};
    bool ok = false;
    {
        std::string out;
        std::string err;
        out.reserve(256);
        ok = encodeValue(L, 1, pretty, 0, out, err);
        if (ok) {
            lua_pushlstring(L, out.data(), out.size());
        } else {
            std::snprintf(errBuf, sizeof(errBuf), "%s", err.c_str());
        }
    }
    if (!ok) {
        return luaL_error(L, "%s", errBuf);
    }
    return 1;
}

int l_json_decode(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    bool preserveNull = lua_toboolean(L, 2) != 0;
    char errBuf[256] = {0};
    bool ok = false;
    {
        JsonParser parser(L, data, len, preserveNull);
        ok = parser.parseRoot();
        if (!ok) {
            std::snprintf(errBuf, sizeof(errBuf), "%s", parser.error().c_str());
        }
    }
    if (!ok) {
        return luaL_error(L, "%s", errBuf);
    }
    return 1;
}

}  // namespace gcpkg
