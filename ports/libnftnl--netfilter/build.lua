-- Netfilter nf_tables netlink library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include/libnftnl", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "nftnl" }
    },
}
