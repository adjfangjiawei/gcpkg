-- iguana--qicosmos 1.2.0 -- header-only gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "iguana--qicosmos",
    version = "1.2.0",
    license = "Apache-2.0",
    homepage = "https://github.com/qicosmos/iguana",
    description = "Universal header-only C++17 reflection and JSON/XML/YAML/PB serialization engine",
    abi_surface = "header-only",

    source = {
        url = "https://codeload.github.com/qicosmos/iguana/tar.gz/refs/tags/1.2.0",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local srcInc = util.join(ctx.src, "iguana")
        local dstInc = util.join(ctx.prefix, "include", "iguana")
        fs.mkdirs(dstInc)
        ctx.exec({ "cp", "-a", srcInc .. "/.", dstInc }, { log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
