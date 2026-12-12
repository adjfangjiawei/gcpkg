-- triplets/x64-windows-clang plugin implementation.
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(util.dirname(GCPKG_PORT_DIR), "_common.lua"))
return common.define(GCPKG_PORT_DIR)
