-- libwebp--webmproject/sharpyuv -- L0 atomic SharpYUV RGB-to-YUV converter library.
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port { mod = "sharpyuv", lib_name = "sharpyuv", cmake_target = "sharpyuv" }
