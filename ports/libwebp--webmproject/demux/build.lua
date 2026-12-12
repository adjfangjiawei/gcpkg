-- libwebp--webmproject/demux -- L2 atomic animated WebP demuxer library.
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port { mod = "demux", lib_name = "webpdemux", cmake_target = "webpdemux" }
