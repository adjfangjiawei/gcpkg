-- libwebp--webmproject/core -- L1 atomic core WebP encoder and decoder library.
local util = require("gcpkg.util")
local webp = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return webp.module_port { mod = "core", lib_name = "webp", cmake_target = "webp" }
