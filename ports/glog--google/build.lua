-- glog 0.7.1 -- gcpkg port definition.
-- Google logging library on the external gflags port.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "glog--google",
    version = "0.7.1",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/glog",
    description = "Google logging library built on gflags",
    source = {
        url = "https://codeload.github.com/google/glog/tar.gz/refs/tags/v0.7.1",
        sha256 = "00e4a87e87b7e7612f519a41e491f16623b12423620006f59f5688bfd8d13b08",
        strip = 1,
    },
    dependencies = {
        "gflags",
      },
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
