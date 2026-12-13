-- nvme-cli 2.16 -- gcpkg port definition.
-- NVMe query CLI built on libnvme.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {},
      binaries = {
        "@PREFIX@/sbin",
      },
    },
}
