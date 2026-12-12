-- cpptrace 0.8.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = function(ctx)
        return {
            includes = { "@PREFIX@/include" },
            libdirs = { "@LIBDIR@" },
            libs = { "cpptrace" },
            defines = ctx.features.enabled["static"] and { "CPPTRACE_STATIC_DEFINE" } or {},
            link_flags = { "-ldl" },
            binaries = {},
        }
    end,
}
