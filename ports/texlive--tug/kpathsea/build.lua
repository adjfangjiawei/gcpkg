-- Pure build procedure for texlive--tug/kpathsea (static metadata in features.yaml).
local util = require("gcpkg.util")
local common = gcpkg.sys.loadchunk(util.join(_G.GCPKG_PORT_DIR, "..", "_common.lua"))

return common.define_component {
    component = "kpathsea",
    subdir = "texk/kpathsea",
    enable = {},
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@PREFIX@/lib" },
        libs = { "kpathsea" },
        binaries = { "@PREFIX@/bin" },
    },
}
