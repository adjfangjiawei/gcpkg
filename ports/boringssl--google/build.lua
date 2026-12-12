-- boringssl--google -- zero-rebuild umbrella composing atomic crypto, ssl, pki, and decrepit.
-- Supported upstream range: BoringSSL 0.20240000.0 .. 0.20999999.0 (default 0.20250114.0).
local util = require("gcpkg.util")
local bssl = gcpkg.sys.loadchunk(util.join(GCPKG_PORT_DIR, "_common.lua"))
return bssl.umbrella_port()
