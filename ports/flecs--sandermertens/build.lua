-- Flecs 4.0.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flecs--sandermertens",
    version = "4.0.4",
    license = "MIT",
    homepage = "https://www.flecs.dev",
    description = "Fast Entity Component System (ECS) for C and C++",
    source = {
        url = "https://codeload.github.com/SanderMertens/flecs/tar.gz/refs/tags/v4.0.4",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    post_install = function(ctx)
        local fs = require("gcpkg.fs")
        local staticLib = ctx.prefix .. "/lib/libflecs_static.a"
        local stdLib = ctx.prefix .. "/lib/libflecs.a"
        if fs.isfile(staticLib) and not fs.isfile(stdLib) then
            ctx.exec({ "ln", "-sf", "libflecs_static.a", stdLib }, { log = ctx.log })
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "flecs" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}
