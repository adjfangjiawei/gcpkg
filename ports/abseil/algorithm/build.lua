-- absl-algorithm 20240722.0 -- atomic header-only Abseil algorithm component.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "abseil/algorithm",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic algorithm container helpers header library",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
        extract_paths = { "*/absl/algorithm/*" },
    },
    dependencies = { "abseil/base", "abseil/meta" },
    install = function(ctx)
        local dst = util.join(ctx.prefix, "include", "absl", "algorithm")
        fs.mkdirs(dst)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "absl", "algorithm") .. "/.", dst }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
