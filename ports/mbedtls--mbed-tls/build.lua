-- mbedtls--mbed-tls -- zero-rebuild umbrella composing atomic crypto, x509, and tls.
-- Supported upstream range: MbedTLS 3.4.0 .. 3.99.99 (default 3.6.2).
local util = require("gcpkg.util")
local mbed = gcpkg.sys.loadchunk(util.join(GCPKG_PORT_DIR, "_common.lua"))
return mbed.umbrella_port()
