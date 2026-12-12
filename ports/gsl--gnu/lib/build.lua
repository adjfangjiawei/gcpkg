-- libgsl 2.8 -- atomic GNU Scientific Library (libgsl + libgslcblas, no CLI binaries).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    autotools = { args = {} },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. "/configure") then
            ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    post_install = function(ctx)
        for _, b in ipairs({ "gsl-histogram", "gsl-randist" }) do
            local p = ctx.prefix .. "/bin/" .. b
            if fs.isfile(p) then fs.rm(p) end
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "gsl", "gslcblas" },
        link_flags = { "-lm" },
        binaries = {},
    },
}
