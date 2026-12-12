-- Oat++ 1.3.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
