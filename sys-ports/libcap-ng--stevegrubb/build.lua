-- Alternate Linux capabilities library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        args = {},
    },
    pre_build = function(ctx)
        require('gcpkg.fs').write(ctx.src .. '/NEWS', '')
        ctx.exec({ 'autoreconf', '-fi' }, { cwd = ctx.src, log = ctx.log })
    end,
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "cap-ng", "drop_ambient" }
    },
}
