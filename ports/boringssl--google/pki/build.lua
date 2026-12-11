-- boringssl--google/pki 0.20250114.0 -- atomic BoringSSL libpki component port.
-- Compiles ONLY PKI_SOURCES from gen/sources.cmake and links against store-managed
-- boringssl--google/crypto (zero duplicate compilation of libcrypto or tests).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "boringssl--google/pki",
    version = "0.20250114.0",
    license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Chromium BoringSSL atomic libpki X.509 certificate verifier library",
    source = {
        url = "https://codeload.github.com/google/boringssl/tar.gz/refs/tags/0.20250114.0",
        strip = 1,
    },
    dependencies = { "boringssl--google/crypto" },
    pre_build = function(ctx)
        local crypto = assert(ctx.dep("boringssl--google/crypto"), "boringssl--google/crypto dep missing")
        local cm = table.concat({
            "cmake_minimum_required(VERSION 3.16)",
            "project(boringssl_pki LANGUAGES C CXX)",
            "set(CMAKE_C_STANDARD 11)",
            "set(CMAKE_CXX_STANDARD 17)",
            "set(CMAKE_CXX_STANDARD_REQUIRED ON)",
            "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
            "include(gen/sources.cmake)",
            "add_library(pki ${PKI_SOURCES})",
            "target_compile_definitions(pki PRIVATE BORINGSSL_IMPLEMENTATION _XOPEN_SOURCE=700)",
            "target_include_directories(pki PUBLIC \"${CMAKE_CURRENT_SOURCE_DIR}/include\" PRIVATE \"${CMAKE_CURRENT_SOURCE_DIR}\" \"" .. crypto.prefix .. "/include\")",
            "find_library(BSSL_CRYPTO_LIB NAMES crypto PATHS \"" .. crypto.prefix .. "/lib\" NO_DEFAULT_PATH REQUIRED)",
            "target_link_libraries(pki PUBLIC \"${BSSL_CRYPTO_LIB}\")",
            "install(TARGETS pki ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)",
            "install(DIRECTORY include/openssl/pki DESTINATION include/openssl)",
            "",
        }, "\n")
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "pki" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
