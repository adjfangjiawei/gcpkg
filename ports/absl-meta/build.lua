-- absl-meta 20240722.0 -- atomic header-only Abseil meta component.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "absl-meta",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic meta type-traits header library",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
        extract_paths = { "*/absl/meta/*" },
    },
    dependencies = { "absl-base" },
    install = function(ctx)
        local dst = util.join(ctx.prefix, "include", "absl", "meta")
        fs.mkdirs(dst)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "absl", "meta") .. "/.", dst }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
