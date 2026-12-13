-- mbedtls--mbed-tls/x509 -- L1 atomic MbedTLS X.509 certificate library.
local util = require("gcpkg.util")
local mbed = load_local("../_common.lua")
return mbed.module_port { mod = "x509", lib_name = "mbedx509" }
