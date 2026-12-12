-- NUMA policy library (libnuma) and numactl tools
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    autotools = {
        args = {},
    },
    post_install = function(ctx)
        -- CLI utilities (numactl, numastat, numademo, memhog, migratepages, migspeed) live in numactl port.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "numa" },
      binaries = {}
    },
}
