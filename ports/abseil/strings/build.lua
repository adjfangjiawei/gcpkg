-- abseil/strings -- pure build procedure (all static metadata lives in features.yaml).
local util = require("gcpkg.util")
local absl = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return absl.module_port { mod = "strings", target_filter = "exclude_cord" }
