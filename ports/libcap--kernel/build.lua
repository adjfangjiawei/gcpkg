-- Linux capabilities library (POSIX.1e)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.make {
    name = "libcap--kernel",
    version = "2.76",
    description = "Linux capabilities library (POSIX.1e)",
    license = "BSD-3-Clause",
    homepage = "https://sites.google.com/site/fullycapable",
    source = {
        url = "https://mirrors.edge.kernel.org/pub/linux/libs/security/linux-privs/libcap2/libcap-2.76.tar.xz",
        sha256 = "629da4ab29900d0f7fcc36227073743119925fd711c99a1689bbf5c9b40c8e6f",
        strip = 1,
    },
    dependencies = {},
    make = {
        source = "libcap",
        vars = function(ctx)
            local v = {
                prefix = ctx.prefix,
                lib = "lib",
            }
            local link = ctx.linkage and ctx.linkage() or nil
            if link == "shared" then v.SHARED = "yes"
            elseif link == "static" then v.SHARED = "no" end
            return v
        end,
        install_target = "install",
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "cap", "psx" },
      binaries = {}
    },
}
