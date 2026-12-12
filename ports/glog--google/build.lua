-- glog 0.7.1 -- gcpkg port definition.
-- Google logging library on the external gflags port.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            HAVE_LINK_H = "1",
            HAVE_DLFCN_H = "1",
            HAVE_ELF_H = "1",
            HAVE_DLADDR = "1",
            HAVE_GLOB_H = "1",
            HAVE_PWD_H = "1",
            HAVE_FCNTL = "1",
            HAVE_PREAD = "1",
            HAVE_POSIX_FADVISE = "1",
        },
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
        "glog",
      },
      binaries = {},
    },
}
