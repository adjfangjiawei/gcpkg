-- libgsl 2.8 -- atomic GNU Scientific Library (libgsl + libgslcblas, no CLI binaries).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    name = "gsl--gnu/lib",
    version = "2.8",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/gsl/",
    description = "Atomic GNU Scientific Library (libgsl + libgslcblas, without CLI utilities)",
    source = {
        url = "https://ftp.gnu.org/gnu/gsl/gsl-2.8.tar.gz",
        sha256 = "6a99eeed15632c6354895b1dd542ed5a855c0f15d9ad1326c6fe2b2c9e423190",
        strip = 1,
    },
    dependencies = {},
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
