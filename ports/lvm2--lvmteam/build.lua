-- lvm2 2.03.43 -- gcpkg port definition.
-- device-mapper / LVM2; configure in tarball, depends on util-linux + libaio.

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.autotools {
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        if not fs.isfile(ctx.src .. '/configure') then
            ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "devmapper",
        "lvm2cmd",
      },
      binaries = {},
    },
}
