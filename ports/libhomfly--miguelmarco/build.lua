-- libhomfly--miguelmarco 1.05 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "libhomfly--miguelmarco",
    version = "1.05",
    license = "Unlicense",
    homepage = "https://github.com/miguelmarco/libhomfly",
    description = "C library to compute the HOMFLY knot polynomial of a link",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/miguelmarco/libhomfly/tar.gz/refs/tags/1.05",
        strip = 1,
    },
    dependencies = { "bdwgc--ivmai/gc" },
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            if fs.isfile(ctx.src .. "/autogen.sh") then
                ctx.exec({ "sh", "autogen.sh" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            else
                ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "homfly" },
    },
}
