-- Linux seccomp filter library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    autotools = {
        args = {},
    },
    post_install = function(ctx)
        -- CLI tool scmp_sys_resolver is split into libseccomp-cli.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "seccomp" }
    },
}
