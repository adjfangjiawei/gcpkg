-- mbedtls--mbed-tls/crypto -- L0 atomic MbedTLS cryptography library.
local util = require("gcpkg.util")
local mbed = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return mbed.module_port { mod = "crypto", lib_name = "mbedcrypto" }
