-- libnvme 1.16.2 -- gcpkg port definition.
-- NVMe ioctl library; depends on the existing liburing port (io_uring path).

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
      libs = {
        "nvme",
      },
      binaries = {},
    },
}
