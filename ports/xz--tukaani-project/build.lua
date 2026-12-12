-- xz 5.8.1 -- XZ / liblzma compression library
-- Layer L0: no gcpkg dependencies. This is ordinary Lua; the
-- declarative recipe only removes boilerplate. Edit freely.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            -- Pre-seed POSIX sysconf probes when CMake try_compile is disabled.
            TUKLIB_CPUCORES_SYSCONF = "1",
            TUKLIB_PHYSMEM_SYSCONF = "1",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lzma" },
        link_flags = { "-lpthread" },
        binaries = { "@PREFIX@/bin" },
    },
}
