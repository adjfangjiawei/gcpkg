-- Pure build procedure for texlive--tug/xetex (static metadata in features.yaml).
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(_G.GCPKG_PORT_DIR, "..", "_common.lua"))

return common.define_component {
    component = "xetex",
    enable = { "--enable-web2c", "--enable-xetex", "--disable-tex", "--disable-pdftex", "--disable-luatex", "--disable-luahbtex" },
}
