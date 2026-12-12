-- jq 1.7.1 -- lightweight and flexible command-line JSON processor + libjq.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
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
