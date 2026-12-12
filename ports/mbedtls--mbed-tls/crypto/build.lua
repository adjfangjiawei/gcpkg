-- mbedtls--mbed-tls/crypto -- L0 atomic MbedTLS cryptography library (mbedcrypto + everest + p256m + canonical headers).
-- Supported upstream range: MbedTLS 3.4.0 .. 3.99.99 (default 3.6.2).
local util = require("gcpkg.util")
local mbed = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return mbed.module_port {
    mod = "crypto",
    lib_name = "mbedcrypto",
    description = "MbedTLS atomic PSA and low-level cryptography library (no X.509/TLS)",
    dependencies = {},
}
