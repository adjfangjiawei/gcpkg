-- boringssl--google/pki -- L1 atomic BoringSSL libpki C++ X.509 certificate verifier library.
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port { mod = "pki", lib_name = "pki" }
