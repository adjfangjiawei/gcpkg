-- libattr 2.5.2 -- gcpkg port definition.
-- Extended attributes (xattr) userspace library.

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    post_install = function(ctx)
        -- CLI utilities (attr, getfattr, setfattr) are provided by the atomic attr-cli port.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "attr",
      },
      binaries = {},
    },
}
