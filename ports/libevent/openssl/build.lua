-- libevent/openssl -- L1 atomic libevent OpenSSL TLS bufferevent library.
-- Supported upstream range: libevent 2.1.8 .. 2.2.99 (default 2.1.12).
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return ev.module_port {
    mod = "openssl",
    lib_name = "event_openssl",
    description = "libevent atomic OpenSSL TLS bufferevent library",
    dependencies = { "libevent/core", "openssl" },
}
