-- boringssl--google/ssl -- L1 atomic BoringSSL libssl TLS 1.3 / QUIC library.
-- Supported upstream range: BoringSSL 0.20240000.0 .. 0.20999999.0 (default 0.20250114.0).
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port {
    mod = "ssl",
    lib_name = "ssl",
    description = "Chromium BoringSSL atomic libssl TLS 1.2/1.3 and QUIC library",
    dependencies = { "boringssl--google/crypto" },
}
