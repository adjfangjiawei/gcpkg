-- libwebp--webmproject/core -- L1 atomic core WebP encoder and decoder library.
-- Supported upstream range: libwebp 1.3.0 .. 1.99.99 (default 1.5.0).
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port {
    mod = "core",
    lib_name = "webp",
    cmake_target = "webp",
    description = "libwebp atomic core WebP image encoder and decoder library",
    dependencies = { "libwebp--webmproject/sharpyuv" },
}
