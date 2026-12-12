-- mbedtls--mbed-tls/tls -- L2 atomic MbedTLS TLS/DTLS protocol library.
local util = require("gcpkg.util")
local mbed = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return mbed.module_port { mod = "tls", lib_name = "mbedtls" }
