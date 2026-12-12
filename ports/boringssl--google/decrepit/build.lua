-- boringssl--google/decrepit -- L2 atomic BoringSSL OpenSSL compatibility shims.
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port { mod = "decrepit", lib_name = "decrepit" }
