-- boringssl--google/crypto -- L0 atomic BoringSSL libcrypto cryptography library.
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port { mod = "crypto", lib_name = "crypto" }
