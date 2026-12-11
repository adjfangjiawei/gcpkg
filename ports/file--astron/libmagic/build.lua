-- libmagic 5.46 -- atomic libmagic file-type identification library (no file CLI).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    name = "file--astron/libmagic",
    version = "5.46",
    license = "BSD-2-Clause",
    homepage = "https://www.darwinsys.com/file/",
    description = "Atomic libmagic file-type identification library and magic.mgc database",
    source = {
        url = "https://astron.com/pub/file/file-5.46.tar.gz",
        sha256 = "c9cc77c7c560c543135edc555af609d5619dbef011997e988ce40a3d75d86088",
        strip = 1,
    },
    dependencies = {},
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. "/configure") then
            ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    post_install = function(ctx)
        -- Remove file(1) CLI binary so it belongs exclusively to file-cli.
        local bin = ctx.prefix .. "/bin/file"
        if fs.isfile(bin) then
            fs.rm(bin)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "magic" },
        binaries = {},
    },
}
