-- udisks2 2.11.2 -- gcpkg port definition.
-- Widest disk-info dependency surface: glib, dbus, libgudev, libatasmart, libnvme (-> liburing), libparted, util-linux, libacl.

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
        "udisks2",
      },
      binaries = {},
    },
}
