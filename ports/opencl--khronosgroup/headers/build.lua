-- opencl-headers 2026.05.29 -- gcpkg port definition.
-- Khronos OpenCL API headers; C probe, no compiled runtime dependency.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "CL", dst = "CL" },
          },
        include = "CL/cl.h",
        flags = {
            "-std=c11",
          },
        license_files = {
            "LICENSE",
          },
        cxx = false,
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {},
      binaries = {},
    },
}
