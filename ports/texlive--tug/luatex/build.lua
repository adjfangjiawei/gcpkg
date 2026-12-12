-- Pure build procedure for texlive--tug/luatex (static metadata in features.yaml).
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(_G.GCPKG_PORT_DIR, "..", "_common.lua"))

return common.define_component {
    component = "luatex",
    enable = { "--enable-web2c", "--enable-luatex", "--enable-luahbtex", "--disable-tex", "--disable-pdftex", "--disable-xetex" },
}
