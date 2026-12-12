-- boringssl--google/pki -- L1 atomic BoringSSL libpki C++ X.509 certificate verifier library.
-- Supported upstream range: BoringSSL 0.20240000.0 .. 0.20999999.0 (default 0.20250114.0).
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port {
    mod = "pki",
    lib_name = "pki",
    description = "Chromium BoringSSL atomic libpki X.509 certificate path verification library",
    dependencies = { "boringssl--google/crypto" },
}
