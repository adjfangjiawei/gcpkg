-- boringssl--google/pki -- L1 atomic BoringSSL libpki C++ X.509 certificate verifier library.
local util = require("gcpkg.util")
local bssl = load_local("../_common.lua")
return bssl.module_port { mod = "pki", lib_name = "pki" }
