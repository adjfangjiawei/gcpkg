-- libtirpc 1.3.6 -- gcpkg port definition.
-- TI-RPC; ships ./configure, depends on rpcsvc-proto headers.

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
        "@PREFIX@/include/tirpc",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "tirpc",
      },
      binaries = {},
    },
}
