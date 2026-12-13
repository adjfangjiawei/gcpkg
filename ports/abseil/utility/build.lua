-- abseil/utility -- pure build procedure (all static metadata lives in features.yaml).
local util = require("gcpkg.util")
local absl = load_local("../_common.lua")
return absl.module_port { mod = "utility", header_only = true }
