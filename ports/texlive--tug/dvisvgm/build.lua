-- Pure build procedure for texlive--tug/dvisvgm (static metadata in features.yaml).
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(_G.GCPKG_PORT_DIR, "..", "_common.lua"))

return common.define_component {
    component = "dvisvgm",
    enable = { "--enable-dvisvgm" },
}
