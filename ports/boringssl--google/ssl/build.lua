-- boringssl--google/ssl 0.20250114.0 -- atomic BoringSSL libssl component port.
-- Compiles ONLY SSL_SOURCES from gen/sources.cmake and links against store-managed
-- boringssl--google/crypto (zero duplicate compilation of libcrypto or tests).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "boringssl--google/ssl",
    version = "0.20250114.0",
    license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Chromium BoringSSL atomic libssl TLS 1.3 / QUIC library",
    source = {
        url = "https://codeload.github.com/google/boringssl/tar.gz/refs/tags/0.20250114.0",
        strip = 1,
    },
    dependencies = { "boringssl--google/crypto" },
    pre_build = function(ctx)
        local crypto = assert(ctx.dep("boringssl--google/crypto"), "boringssl--google/crypto dep missing")
        local cm = table.concat({
            "cmake_minimum_required(VERSION 3.16)",
            "project(boringssl_ssl LANGUAGES C CXX)",
            "set(CMAKE_C_STANDARD 11)",
            "set(CMAKE_CXX_STANDARD 17)",
            "set(CMAKE_CXX_STANDARD_REQUIRED ON)",
            "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
            "include(gen/sources.cmake)",
            "add_library(ssl ${SSL_SOURCES})",
            "target_compile_definitions(ssl PRIVATE BORINGSSL_IMPLEMENTATION _XOPEN_SOURCE=700)",
            "target_include_directories(ssl PUBLIC \"${CMAKE_CURRENT_SOURCE_DIR}/include\" PRIVATE \"${CMAKE_CURRENT_SOURCE_DIR}\" \"" .. crypto.prefix .. "/include\")",
            "find_library(BSSL_CRYPTO_LIB NAMES crypto PATHS \"" .. crypto.prefix .. "/lib\" NO_DEFAULT_PATH REQUIRED)",
            "target_link_libraries(ssl PUBLIC \"${BSSL_CRYPTO_LIB}\")",
            "install(TARGETS ssl ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)",
            "install(FILES include/openssl/ssl.h include/openssl/ssl3.h include/openssl/tls1.h include/openssl/dtls1.h include/openssl/srtp.h DESTINATION include/openssl)",
            "",
        }, "\n")
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ssl" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
