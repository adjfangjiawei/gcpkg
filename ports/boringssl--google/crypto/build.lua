-- boringssl--google/crypto -- L0 atomic BoringSSL libcrypto cryptography library.
local util = require("gcpkg.util")
local bssl = load_local("../_common.lua")
return bssl.module_port { mod = "crypto", lib_name = "crypto" }
