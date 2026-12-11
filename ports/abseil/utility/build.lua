-- absl-utility 20240722.0 -- atomic header-only Abseil utility component.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "abseil/utility",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Abseil atomic utility header library",
    source = {
        url = "https://codeload.github.com/abseil/abseil-cpp/tar.gz/refs/tags/20240722.0",
        strip = 1,
        extract_paths = { "*/absl/utility/*" },
    },
    dependencies = { "abseil/base", "abseil/meta" },
    install = function(ctx)
        local dst = util.join(ctx.prefix, "include", "absl", "utility")
        fs.mkdirs(dst)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "absl", "utility") .. "/.", dst }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
