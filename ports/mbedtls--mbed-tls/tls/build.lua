-- mbedtls--mbed-tls/tls -- L2 atomic MbedTLS TLS/DTLS protocol library.
-- Supported upstream range: MbedTLS 3.4.0 .. 3.99.99 (default 3.6.2).
local util = require("gcpkg.util")
local mbed = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return mbed.module_port {
    mod = "tls",
    lib_name = "mbedtls",
    description = "MbedTLS atomic TLS 1.2/1.3 and DTLS protocol library",
    dependencies = { "mbedtls--mbed-tls/x509", "mbedtls--mbed-tls/crypto" },
}
