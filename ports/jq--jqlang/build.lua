-- jq 1.7.1 -- lightweight and flexible command-line JSON processor + libjq.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "jq--jqlang",
    version = "1.7.1",
    license = "MIT",
    homepage = "https://jqlang.github.io/jq/",
    description = "Lightweight and flexible command-line JSON processor and C library",
    abi_surface = "c",
    source = {
        url = "https://github.com/jqlang/jq/releases/download/jq-1.7.1/jq-1.7.1.tar.gz",
        strip = 1,
    },
    dependencies = { "oniguruma--kkos" },
    autotools = {
        args = function(ctx)
            local onig = ctx.dep("oniguruma--kkos")
            if onig and onig.prefix then
                return { "--with-oniguruma=" .. onig.prefix }
            end
            return {}
        end,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "jq" },
        link_flags = { "-lm" },
        binaries = { "@PREFIX@/bin" },
    },
}
