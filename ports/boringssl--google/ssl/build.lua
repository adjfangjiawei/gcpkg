-- boringssl--google/ssl -- L1 atomic BoringSSL libssl TLS 1.3 / QUIC library.
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return bssl.module_port { mod = "ssl", lib_name = "ssl" }
