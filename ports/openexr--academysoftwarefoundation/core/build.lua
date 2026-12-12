-- openexr-core 3.3.2 -- atomic pure-C OpenEXRCore HDR codec library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        defines = {
            OPENEXR_BUILD_TOOLS = "OFF",
            OPENEXR_BUILD_EXAMPLES = "OFF",
            OPENEXR_INSTALL_TOOLS = "OFF",
        },
    },
    post_install = function(ctx)
        -- Prune C++ higher-layer libraries so this atomic port owns ONLY OpenEXRCore
        for _, l in ipairs({ "Iex", "IlmThread", "OpenEXR", "OpenEXRUtil" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. l .. "[-%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/OpenEXR" },
        libdirs = { "@LIBDIR@" },
        libs = { "OpenEXRCore" },
        binaries = {},
    },
}
