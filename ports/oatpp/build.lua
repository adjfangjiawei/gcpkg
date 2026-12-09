-- Oat++ 1.3.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "oatpp",
    version = "1.3.0",
    license = "Apache-2.0",
    homepage = "https://oatpp.io",
    description = "Light and powerful zero-dependency C++ web framework",
    source = {
        url = "https://codeload.github.com/oatpp/oatpp/tar.gz/refs/tags/1.3.0",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = function(ctx)
        local ver = tostring(ctx.version or "1.3.0")
        return {
            includes = { ctx.prefix .. "/include/oatpp-" .. ver .. "/oatpp", ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib/oatpp-" .. ver, ctx.prefix .. "/lib" },
            libs = { "oatpp" },
            binaries = {},
        }
    end,
}
