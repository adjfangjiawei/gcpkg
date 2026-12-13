local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(_G.GCPKG_PORT_DIR), "_common.lua"))
return common.component("swresample")
