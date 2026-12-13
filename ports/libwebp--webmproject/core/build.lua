-- libwebp--webmproject/core -- L1 atomic core WebP encoder and decoder library.
local util = require("gcpkg.util")
local webp = load_local("../_common.lua")
return webp.module_port { mod = "core", lib_name = "webp", cmake_target = "webp" }
