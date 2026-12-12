-- libwebp--webmproject/demux -- L2 atomic animated WebP demuxer library.
-- Supported upstream range: libwebp 1.3.0 .. 1.99.99 (default 1.5.0).
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port {
    mod = "demux",
    lib_name = "webpdemux",
    cmake_target = "webpdemux",
    description = "libwebp atomic WebP container and animation demuxer library",
    dependencies = { "libwebp--webmproject/core" },
}
