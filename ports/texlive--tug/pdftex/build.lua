-- Pure build procedure for texlive--tug/pdftex (static metadata in features.yaml).
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(_G.GCPKG_PORT_DIR, "..", "_common.lua"))

return common.define_component {
    component = "pdftex",
    enable = { "--enable-web2c", "--enable-pdftex", "--disable-tex", "--disable-etex", "--disable-xetex", "--disable-luatex", "--disable-luahbtex" },
}
