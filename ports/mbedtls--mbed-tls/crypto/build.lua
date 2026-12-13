-- mbedtls--mbed-tls/crypto -- L0 atomic MbedTLS cryptography library.
local util = require("gcpkg.util")
local mbed = load_local("../_common.lua")
return mbed.module_port { mod = "crypto", lib_name = "mbedcrypto" }
