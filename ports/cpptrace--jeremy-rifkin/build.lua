-- cpptrace 0.8.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "cpptrace--jeremy-rifkin",
    version = "0.8.2",
    license = "MIT",
    homepage = "https://github.com/jeremy-rifkin/cpptrace",
    description = "Simple, portable, and self-contained stacktrace library for C++11 and newer",
    source = {
        url = "https://codeload.github.com/jeremy-rifkin/cpptrace/tar.gz/refs/tags/v0.8.2",
        strip = 1,
    },
    dependencies = { "zstd--facebook" },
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
