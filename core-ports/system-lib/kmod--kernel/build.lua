-- Linux kernel module handling library and tools
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = function(ctx)
            return {
                distconfdir = ctx.prefix .. '/etc/depmod.d',
                moduledir = ctx.prefix .. '/lib/modules',
            }
        end,
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "kmod" },
      link_flags = { "-Wl,-rpath,@LIBDIR@" },
    },
}
