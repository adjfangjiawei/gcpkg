-- quickjs 2025-04-26 -- tiny embeddable ES2023 JavaScript engine in C by Fabrice Bellard.
local recipe = require("gcpkg.recipe")

return recipe.make {
    name = "quickjs",
    version = "2025-04-26",
    license = "MIT",
    homepage = "https://bellard.org/quickjs/",
    description = "Small and embeddable ES2023 JavaScript engine in C (qjs, qjsc, libquickjs)",
    source = {
        url = "https://bellard.org/quickjs/quickjs-2025-04-26.tar.xz",
        strip = 1,
    },
    dependencies = {},
    make = {
        vars = function(ctx)
            return {
                PREFIX = ctx.prefix,
                CONFIG_CLANG = "y",
            }
        end,
        targets = { "libquickjs.a", "qjs", "qjsc" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include/quickjs" },
        libdirs = { "@PREFIX@/lib/quickjs" },
        libs = { "quickjs" },
        binaries = { "@PREFIX@/bin" },
    },
}
