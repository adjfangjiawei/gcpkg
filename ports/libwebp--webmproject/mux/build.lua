-- libwebp--webmproject/mux -- L2 atomic animated WebP muxer library.
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port { mod = "mux", lib_name = "webpmux", cmake_target = "libwebpmux" }
