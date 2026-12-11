-- gperf 3.1 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "gperf--gnu",
    version = "3.1",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/gperf/",
    description = "GNU perfect hash function generator",
    source = {
        url = "https://ftp.gnu.org/pub/gnu/gperf/gperf-3.1.tar.gz",
        strip = 1,
    },
    dependencies = {  },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
