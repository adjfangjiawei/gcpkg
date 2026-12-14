return dofile(assert(debug.getinfo(1, "S").source:match("^@?(.*)[/\\][^/\\]+$")) .. "/../_common.lua").atom({
    atom_name = "tls-openssl",
    lib_name = "lws_tls",
    extra_inc_deps = { "ports/openssl/ssl", "ports/openssl/crypto" },
    sources = {
        "lib/tls/tls.c",
        "lib/tls/tls-network.c",
        "lib/tls/tls-sessions.c",
        "lib/tls/tls-client.c",
        "lib/tls/tls-server.c",
        "lib/tls/openssl/openssl-tls.c",
        "lib/tls/openssl/openssl-x509.c",
        "lib/tls/openssl/openssl-ssl.c",
        "lib/tls/openssl/openssl-session.c",
        "lib/tls/openssl/openssl-client.c",
        "lib/tls/openssl/openssl-server.c",
    },
})
