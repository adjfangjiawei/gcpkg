-- iptables / nftables userspace packet filtering tools and libxtables
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "xtables", "ip4tc", "ip6tc", "iptc" },
      binaries = { "@PREFIX@/sbin" }
    },
}
