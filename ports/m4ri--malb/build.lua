-- m4ri 20240729 -- Method of the Four Russians Inversion over GF(2) (pure C, Clang static).
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-openmp" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "m4ri" },
        link_flags = { "-lm" },
    },
}
