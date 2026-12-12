-- boringssl--google/decrepit -- L2 atomic BoringSSL OpenSSL compatibility shims.
-- Supported upstream range: BoringSSL 0.20240000.0 .. 0.20999999.0 (default 0.20250114.0).
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port {
    mod = "decrepit",
    lib_name = "decrepit",
    description = "Chromium BoringSSL atomic libdecrepit legacy OpenSSL compatibility shims",
    dependencies = { "boringssl--google/crypto", "boringssl--google/ssl" },
}
