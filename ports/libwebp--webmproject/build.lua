-- libwebp--webmproject -- zero-rebuild umbrella composing atomic sharpyuv, core, demux, and mux.
-- Supported upstream range: libwebp 1.3.0 .. 1.99.99 (default 1.5.0).
local util = require("gcpkg.util")
local webp = load_local("_common.lua")
return webp.umbrella_port()
