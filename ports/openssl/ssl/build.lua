-- Atomic `ports/openssl/ssl` (Boundary #48 — lightweight CMake, links atomic ports/openssl/crypto).
local common = load_local("../_common.lua")
return common.component {
    lib_name = "ssl",
    pc_name = "libssl",
    cmake_package = "OpenSSLSSL",
    cmake_target = "OpenSSL::SSL",
    src_dirs = { "ssl" },
    install_headers = {
        { src = "include/openssl/ssl.h", dst = "openssl/ssl.h" },
        { src = "include/openssl/ssl2.h", dst = "openssl/ssl2.h" },
        { src = "include/openssl/ssl3.h", dst = "openssl/ssl3.h" },
        { src = "include/openssl/tls1.h", dst = "openssl/tls1.h" },
        { src = "include/openssl/dtls1.h", dst = "openssl/dtls1.h" },
        { src = "include/openssl/srtp.h", dst = "openssl/srtp.h" },
        { src = "include/openssl/quic.h", dst = "openssl/quic.h" },
    },
}
