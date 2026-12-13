-- libusb 1.0.30 -- gcpkg port definition.
-- Userspace USB access: GitHub tag archives ship configure.ac, so pre_build runs autoreconf.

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
        -- Static libbrotlidec needs libbrotlicommon; pkg-config does not add it.
        if ctx.name == "fontconfig--freedesktop" then
            ctx.env.LIBS = "-lbrotlicommon " .. (ctx.env.LIBS or "")
        end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/libusb-1.0",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "usb-1.0",
      },
      binaries = {},
    },
}
