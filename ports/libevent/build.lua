-- libevent -- zero-rebuild umbrella composing atomic core, extra, pthreads, and openssl.
-- Supported upstream range: libevent 2.1.8 .. 2.2.99 (default 2.1.12).
local util = require("gcpkg.util")
local ev = gcpkg.sys.loadchunk(util.join(GCPKG_PORT_DIR, "_common.lua"))
return ev.umbrella_port()
