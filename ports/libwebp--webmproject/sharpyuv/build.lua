-- libwebp--webmproject/sharpyuv -- L0 atomic SharpYUV RGB-to-YUV converter library.
-- Supported upstream range: libwebp 1.3.0 .. 1.99.99 (default 1.5.0).
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port {
    mod = "sharpyuv",
    lib_name = "sharpyuv",
    cmake_target = "sharpyuv",
    description = "libwebp atomic SharpYUV RGB-to-YUV color conversion library",
    dependencies = {},
}
