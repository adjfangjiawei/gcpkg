#include "FastJson.h"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

namespace gcpkg {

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

void encodeValue(lua_State* L, int idx, bool pretty, int depth, std::string& out) {
    if (depth > 128) {
        luaL_error(L, "json.encode: nesting depth exceeded");
    }
    idx = lua_absindex(L, idx);
    int t = lua_type(L, idx);
    switch (t) {
        case LUA_TNIL:
            out += "null";
            return;
        case LUA_TBOOLEAN:
            out += lua_toboolean(L, idx) ? "true" : "false";
            return;
        case LUA_TNUMBER:
            if (lua_isinteger(L, idx)) {
                out += std::to_string(lua_tointeger(L, idx));
            } else {
                double d = lua_tonumber(L, idx);
                if (!std::isfinite(d)) {
                    out += "null";
                } else {
                    char buf[64];
                    std::snprintf(buf, sizeof(buf), "%.17g", d);
                    out += buf;
                }
            }
            return;
        case LUA_TSTRING: {
            std::size_t len = 0;
            const char* s = lua_tolstring(L, idx, &len);
            appendEscaped(out, s, len);
            return;
        }
        case LUA_TTABLE: {
            // Determine whether table is a dense 1..N array.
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
                out += "{}";
                return;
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
                    encodeValue(L, -1, pretty, depth + 1, out);
                    lua_pop(L, 1);
                }
                if (pretty) {
                    out.push_back('\n');
                    appendIndent(out, depth);
                }
                out.push_back(']');
                return;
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
                encodeValue(L, -1, pretty, depth + 1, out);
                lua_pop(L, 1);
            }
            if (pretty && !entries.empty()) {
                out.push_back('\n');
                appendIndent(out, depth);
            }
            out.push_back('}');
            return;
        }
        default: {
            std::string s = luaL_tolstring(L, idx, nullptr);
            lua_pop(L, 1);
            appendEscaped(out, s.data(), s.size());
            return;
        }
    }
}

class JsonParser {
public:
    JsonParser(lua_State* L, const char* data, std::size_t len)
        : L_(L), data_(data), len_(len), pos_(0) {}

    void parseRoot() {
        skipWs();
        parseValue(0);
        skipWs();
        if (pos_ != len_) {
            fail("trailing characters after JSON value");
        }
    }

private:
    lua_State* L_;
    const char* data_;
    std::size_t len_;
    std::size_t pos_;

    void fail(const char* msg) {
        luaL_error(L_, "json.decode error at byte %d: %s", static_cast<int>(pos_ + 1), msg);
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

    unsigned int parseHex4() {
        if (pos_ + 4 > len_) fail("truncated \\u escape");
        unsigned int v = 0;
        for (int i = 0; i < 4; ++i) {
            char c = data_[pos_++];
            v <<= 4;
            if (c >= '0' && c <= '9') v |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') v |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') v |= static_cast<unsigned int>(c - 'A' + 10);
            else fail("invalid hex digit in \\u escape");
        }
        return v;
    }

    std::string parseString() {
        if (pos_ >= len_ || data_[pos_] != '"') fail("expected '\"'");
        ++pos_;
        std::string out;
        std::size_t chunkStart = pos_;
        while (pos_ < len_) {
            unsigned char c = static_cast<unsigned char>(data_[pos_]);
            if (c == '"') {
                if (pos_ > chunkStart) out.append(data_ + chunkStart, pos_ - chunkStart);
                ++pos_;
                return out;
            }
            if (c == '\\') {
                if (pos_ > chunkStart) out.append(data_ + chunkStart, pos_ - chunkStart);
                ++pos_;
                if (pos_ >= len_) fail("unterminated string escape");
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
                        unsigned int cp = parseHex4();
                        if (cp >= 0xD800 && cp <= 0xDBFF && pos_ + 2 <= len_ &&
                            data_[pos_] == '\\' && data_[pos_ + 1] == 'u') {
                            pos_ += 2;
                            unsigned int low = parseHex4();
                            if (low >= 0xDC00 && low <= 0xDFFF) {
                                cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                            }
                        }
                        appendUtf8(out, cp);
                        break;
                    }
                    default: fail("invalid escape character");
                }
                chunkStart = pos_;
            } else if (c < 0x20) {
                fail("unescaped control character in string");
            } else {
                ++pos_;
            }
        }
        fail("unterminated string");
        return "";
    }

    void parseNumber() {
        std::size_t start = pos_;
        bool isFloat = false;
        if (pos_ < len_ && data_[pos_] == '-') ++pos_;
        if (pos_ >= len_) fail("invalid number");
        if (data_[pos_] == '0') {
            ++pos_;
        } else if (data_[pos_] >= '1' && data_[pos_] <= '9') {
            while (pos_ < len_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
        } else {
            fail("invalid number");
        }
        if (pos_ < len_ && data_[pos_] == '.') {
            isFloat = true;
            ++pos_;
            if (pos_ >= len_ || data_[pos_] < '0' || data_[pos_] > '9') fail("invalid fraction");
            while (pos_ < len_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
        }
        if (pos_ < len_ && (data_[pos_] == 'e' || data_[pos_] == 'E')) {
            isFloat = true;
            ++pos_;
            if (pos_ < len_ && (data_[pos_] == '+' || data_[pos_] == '-')) ++pos_;
            if (pos_ >= len_ || data_[pos_] < '0' || data_[pos_] > '9') fail("invalid exponent");
            while (pos_ < len_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
        }
        std::string numStr(data_ + start, pos_ - start);
        if (!isFloat) {
            char* end = nullptr;
            errno = 0;
            long long iv = std::strtoll(numStr.c_str(), &end, 10);
            if (errno == 0 && end && *end == '\0') {
                lua_pushinteger(L_, static_cast<lua_Integer>(iv));
                return;
            }
        }
        char* end = nullptr;
        double dv = std::strtod(numStr.c_str(), &end);
        if (!end || *end != '\0') fail("invalid number");
        lua_pushnumber(L_, dv);
    }

    void parseArray(int depth) {
        ++pos_;  // '['
        lua_newtable(L_);
        skipWs();
        if (pos_ < len_ && data_[pos_] == ']') {
            ++pos_;
            return;
        }
        lua_Integer idx = 1;
        while (true) {
            skipWs();
            parseValue(depth + 1);
            lua_rawseti(L_, -2, idx++);
            skipWs();
            if (pos_ >= len_) fail("unterminated array");
            if (data_[pos_] == ']') {
                ++pos_;
                return;
            }
            if (data_[pos_] != ',') fail("expected ',' or ']' in array");
            ++pos_;
        }
    }

    void parseObject(int depth) {
        ++pos_;  // '{'
        lua_newtable(L_);
        skipWs();
        if (pos_ < len_ && data_[pos_] == '}') {
            ++pos_;
            return;
        }
        while (true) {
            skipWs();
            std::string key = parseString();
            skipWs();
            if (pos_ >= len_ || data_[pos_] != ':') fail("expected ':' after object key");
            ++pos_;
            skipWs();
            lua_pushlstring(L_, key.data(), key.size());
            parseValue(depth + 1);
            lua_rawset(L_, -3);
            skipWs();
            if (pos_ >= len_) fail("unterminated object");
            if (data_[pos_] == '}') {
                ++pos_;
                return;
            }
            if (data_[pos_] != ',') fail("expected ',' or '}' in object");
            ++pos_;
        }
    }

    void parseValue(int depth) {
        if (depth > 128) fail("nesting depth exceeded");
        if (pos_ >= len_) fail("unexpected end of JSON");
        luaL_checkstack(L_, 8, "json.decode stack overflow");
        char c = data_[pos_];
        if (c == '"') {
            std::string s = parseString();
            lua_pushlstring(L_, s.data(), s.size());
        } else if (c == '{') {
            parseObject(depth);
        } else if (c == '[') {
            parseArray(depth);
        } else if (c == 't' && pos_ + 4 <= len_ && std::memcmp(data_ + pos_, "true", 4) == 0) {
            pos_ += 4;
            lua_pushboolean(L_, 1);
        } else if (c == 'f' && pos_ + 5 <= len_ && std::memcmp(data_ + pos_, "false", 5) == 0) {
            pos_ += 5;
            lua_pushboolean(L_, 0);
        } else if (c == 'n' && pos_ + 4 <= len_ && std::memcmp(data_ + pos_, "null", 4) == 0) {
            pos_ += 4;
            lua_pushnil(L_);
        } else if (c == '-' || (c >= '0' && c <= '9')) {
            parseNumber();
        } else {
            fail("unexpected token");
        }
    }
};

}  // namespace

int l_json_encode(lua_State* L) {
    bool pretty = lua_toboolean(L, 2) != 0;
    std::string out;
    out.reserve(256);
    encodeValue(L, 1, pretty, 0, out);
    lua_pushlstring(L, out.data(), out.size());
    return 1;
}

int l_json_decode(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    JsonParser parser(L, data, len);
    parser.parseRoot();
    return 1;
}

}  // namespace gcpkg
