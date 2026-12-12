-- Pure build procedure for readerwriterqueue--cameron314 (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "atomicops.h", dst = "readerwriterqueue/atomicops.h" },
            { src = "readerwriterqueue.h", dst = "readerwriterqueue/readerwriterqueue.h" },
            { src = "readerwritercircularbuffer.h", dst = "readerwriterqueue/readerwritercircularbuffer.h" },
        },
        include = "readerwriterqueue/readerwriterqueue.h",
        cxx = true,
        cmake_package = "readerwriterqueue",
        cmake_target = "readerwriterqueue::readerwriterqueue",
        pc_name = "readerwriterqueue",
        license_files = { "LICENSE.md" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}
