-- libunwind 1.8.3 -- gcpkg port definition.
-- Stack unwinding; upstream CMakeLists.txt is Visual-Studio-only, so the autotools build is used (tag archive needs autoreconf).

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
        "unwind",
      },
      binaries = {},
    },
}
