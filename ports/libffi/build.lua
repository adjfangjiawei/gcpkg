-- libffi 3.4.8 -- Foreign function interface library
-- Layer L0: no gcpkg dependencies. This is ordinary Lua; the
-- declarative recipe only removes boilerplate. Edit freely.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        -- libffi 3.4.8 re-execs itself into a per-target builddir when
        -- configure is called with an absolute path; gcpkg already owns the
        -- out-of-tree build directory, so keep the Autotools run in srcdir.
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ffi" },
    },
}
