-- abseil/cord -- pure build procedure (all static metadata lives in features.yaml).
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return absl.module_port { mod = "cord", subdir = "strings", target_filter = "only_cord" }
