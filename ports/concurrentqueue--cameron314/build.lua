-- Pure build procedure for concurrentqueue--cameron314 (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "concurrentqueue.h", dst = "moodycamel/concurrentqueue.h" },
            { src = "blockingconcurrentqueue.h", dst = "moodycamel/blockingconcurrentqueue.h" },
            { src = "lightweightsemaphore.h", dst = "moodycamel/lightweightsemaphore.h" },
            { src = "concurrentqueue.h", dst = "concurrentqueue/moodycamel/concurrentqueue.h" },
            { src = "blockingconcurrentqueue.h", dst = "concurrentqueue/moodycamel/blockingconcurrentqueue.h" },
            { src = "lightweightsemaphore.h", dst = "concurrentqueue/moodycamel/lightweightsemaphore.h" },
        },
        include = "moodycamel/concurrentqueue.h",
        cxx = true,
        cmake_package = "concurrentqueue",
        cmake_target = "concurrentqueue::concurrentqueue",
        pc_name = "concurrentqueue",
        license_files = { "LICENSE.md" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}
