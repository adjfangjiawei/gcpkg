-- mbedtls--mbed-tls/x509 -- L1 atomic MbedTLS X.509 certificate parsing/verification library.
-- Supported upstream range: MbedTLS 3.4.0 .. 3.99.99 (default 3.6.2).
local util = require("gcpkg.util")
local mbed = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return mbed.module_port {
    mod = "x509",
    lib_name = "mbedx509",
    description = "MbedTLS atomic X.509 certificate, CRL, CSR, and PKCS#7 library",
    dependencies = { "mbedtls--mbed-tls/crypto" },
}
