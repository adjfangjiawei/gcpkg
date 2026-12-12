-- Linux io_uring helper library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    make = {
        targets = { "library" },
        install_target = "install",
    },
    pre_build = function(ctx)
        local cmd = { './configure', '--prefix=' .. ctx.prefix,
                      '--libdir=' .. ctx.prefix .. '/lib',
                      '--includedir=' .. ctx.prefix .. '/include' }
        for _, a in ipairs(ctx.all_args and ctx.all_args() or {}) do
            cmd[#cmd + 1] = a
        end
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
    end,
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "uring" }
    },
}
