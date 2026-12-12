-- libmagic 5.46 -- atomic libmagic file-type identification library (no file CLI).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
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
