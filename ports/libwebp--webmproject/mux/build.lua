-- libwebp--webmproject/mux -- L2 atomic animated WebP muxer library.
local util = require("gcpkg.util")
local webp = load_local("../_common.lua")
return webp.module_port { mod = "mux", lib_name = "webpmux", cmake_target = "libwebpmux" }
