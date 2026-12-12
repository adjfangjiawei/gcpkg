-- triplets/arm64-linux-gcc -- pure build procedure (all static metadata in features.yaml).
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return common.triplet_port()
