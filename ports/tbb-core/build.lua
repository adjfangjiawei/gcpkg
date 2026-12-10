-- tbb-core 2022.0.0 -- atomic onetbb-suite tbb component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "tbb-core", version = "2022.0.0", license = "Apache-2.0",
    homepage = "https://oneapi-src.github.io/oneTBB/",
    description = "oneTBB atomic parallel algorithms, task_arena, and concurrent containers library",
    source = { url = "https://codeload.github.com/oneapi-src/oneTBB/tar.gz/refs/tags/v2022.0.0", strip = 1 },
    dependencies = {  },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "tbbmalloc", "tbbmalloc_proxy" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "tbb" }, binaries = {} },
}
