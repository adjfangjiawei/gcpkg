#pragma once

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace gcpkg {

// Zero-dependency FIPS 180-4 SHA-256 implementation for internal content-addressed
// slot hashing and file verification (no OpenSSL dependency in the C++ microkernel).
class Sha256 {
public:
    Sha256() { reset(); }

    void reset() {
        state_[0] = 0x6a09e667u;
        state_[1] = 0xbb67ae85u;
        state_[2] = 0x3c6ef372u;
        state_[3] = 0xa54ff53au;
        state_[4] = 0x510e527fu;
        state_[5] = 0x9b05688cu;
        state_[6] = 0x1f83d9abu;
        state_[7] = 0x5be0cd19u;
        bitLen_ = 0;
        bufLen_ = 0;
    }

    void update(const uint8_t* data, std::size_t len) {
        for (std::size_t i = 0; i < len; ++i) {
            buf_[bufLen_++] = data[i];
            if (bufLen_ == 64) {
                transform(buf_);
                bitLen_ += 512;
                bufLen_ = 0;
            }
        }
    }

    void update(const char* data, std::size_t len) {
        update(reinterpret_cast<const uint8_t*>(data), len);
    }

    std::string finalHex() {
        std::size_t i = bufLen_;
        buf_[i++] = 0x80u;
        if (i > 56) {
            while (i < 64) buf_[i++] = 0;
            transform(buf_);
            i = 0;
        }
        while (i < 56) buf_[i++] = 0;

        bitLen_ += static_cast<uint64_t>(bufLen_) * 8u;
        for (int b = 7; b >= 0; --b) {
            buf_[56 + (7 - b)] = static_cast<uint8_t>((bitLen_ >> (b * 8)) & 0xffu);
        }
        transform(buf_);

        static const char kHex[] = "0123456789abcdef";
        std::string out(64, '0');
        for (int s = 0; s < 8; ++s) {
            uint32_t w = state_[s];
            for (int n = 0; n < 8; ++n) {
                out[static_cast<std::size_t>(s * 8 + n)] = kHex[(w >> (28 - n * 4)) & 0xfu];
            }
        }
        return out;
    }

    static std::string hashString(const char* data, std::size_t len) {
        Sha256 ctx;
        ctx.update(data, len);
        return ctx.finalHex();
    }

    static bool hashFile(const std::string& path, std::string& outHex) {
#if defined(_WIN32)
        int wn = MultiByteToWideChar(CP_UTF8, 0, path.c_str(), static_cast<int>(path.size()), nullptr, 0);
        std::wstring wp(wn > 0 ? static_cast<std::size_t>(wn) : 0, L'\0');
        if (wn > 0) MultiByteToWideChar(CP_UTF8, 0, path.c_str(), static_cast<int>(path.size()), wp.data(), wn);
        std::FILE* fp = wp.empty() ? std::fopen(path.c_str(), "rb") : _wfopen(wp.c_str(), L"rb");
#else
        std::FILE* fp = std::fopen(path.c_str(), "rb");
#endif
        if (!fp) return false;
        Sha256 ctx;
        uint8_t buf[65536];
        std::size_t n = 0;
        while ((n = std::fread(buf, 1, sizeof(buf), fp)) > 0) {
            ctx.update(buf, n);
        }
        bool err = (std::ferror(fp) != 0);
        std::fclose(fp);
        if (err) return false;
        outHex = ctx.finalHex();
        return true;
    }

private:
    static inline uint32_t rotr(uint32_t x, uint32_t n) { return (x >> n) | (x << (32u - n)); }

    void transform(const uint8_t block[64]) {
        static const uint32_t k[64] = {
            0x428a2f98u, 0x71374491u, 0xb5c0fbcfu, 0xe9b5dba5u, 0x3956c25bu, 0x59f111f1u, 0x923f82a4u, 0xab1c5ed5u,
            0xd807aa98u, 0x12835b01u, 0x243185beu, 0x550c7dc3u, 0x72be5d74u, 0x80deb1feu, 0x9bdc06a7u, 0xc19bf174u,
            0xe49b69c1u, 0xefbe4786u, 0x0fc19dc6u, 0x240ca1ccu, 0x2de92c6fu, 0x4a7484aau, 0x5cb0a9dcu, 0x76f988dau,
            0x983e5152u, 0xa831c66du, 0xb00327c8u, 0xbf597fc7u, 0xc6e00bf3u, 0xd5a79147u, 0x06ca6351u, 0x14292967u,
            0x27b70a85u, 0x2e1b2138u, 0x4d2c6dfcu, 0x53380d13u, 0x650a7354u, 0x766a0abbu, 0x81c2c92eu, 0x92722c85u,
            0xa2bfe8a1u, 0xa81a664bu, 0xc24b8b70u, 0xc76c51a3u, 0xd192e819u, 0xd6990624u, 0xf40e3585u, 0x106aa070u,
            0x19a4c116u, 0x1e376c08u, 0x2748774cu, 0x34b0bcb5u, 0x391c0cb3u, 0x4ed8aa4au, 0x5b9cca4fu, 0x682e6ff3u,
            0x748f82eeu, 0x78a5636fu, 0x84c87814u, 0x8cc70208u, 0x90befffau, 0xa4506cebu, 0xbef9a3f7u, 0xc67178f2u,
        };
        uint32_t m[64];
        for (int i = 0; i < 16; ++i) {
            m[i] = (static_cast<uint32_t>(block[i * 4]) << 24) |
                   (static_cast<uint32_t>(block[i * 4 + 1]) << 16) |
                   (static_cast<uint32_t>(block[i * 4 + 2]) << 8) |
                   static_cast<uint32_t>(block[i * 4 + 3]);
        }
        for (int i = 16; i < 64; ++i) {
            uint32_t s0 = rotr(m[i - 15], 7) ^ rotr(m[i - 15], 18) ^ (m[i - 15] >> 3);
            uint32_t s1 = rotr(m[i - 2], 17) ^ rotr(m[i - 2], 19) ^ (m[i - 2] >> 10);
            m[i] = m[i - 16] + s0 + m[i - 7] + s1;
        }
        uint32_t a = state_[0], b = state_[1], c = state_[2], d = state_[3];
        uint32_t e = state_[4], f = state_[5], g = state_[6], h = state_[7];
        for (int i = 0; i < 64; ++i) {
            uint32_t S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
            uint32_t ch = (e & f) ^ ((~e) & g);
            uint32_t temp1 = h + S1 + ch + k[i] + m[i];
            uint32_t S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
            uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
            uint32_t temp2 = S0 + maj;
            h = g; g = f; f = e; e = d + temp1;
            d = c; c = b; b = a; a = temp1 + temp2;
        }
        state_[0] += a; state_[1] += b; state_[2] += c; state_[3] += d;
        state_[4] += e; state_[5] += f; state_[6] += g; state_[7] += h;
    }

    uint32_t state_[8];
    uint64_t bitLen_;
    uint8_t buf_[64];
    std::size_t bufLen_;
};

}  // namespace gcpkg
