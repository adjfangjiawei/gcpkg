-- boringssl--google/crypto -- L0 atomic BoringSSL libcrypto cryptography library.
-- Supported upstream range: BoringSSL 0.20240000.0 .. 0.20999999.0 (default 0.20250114.0).
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port {
    mod = "crypto",
    lib_name = "crypto",
    description = "Chromium BoringSSL atomic libcrypto cryptography library (zero deps, pure C ABI)",
    dependencies = {},
}
