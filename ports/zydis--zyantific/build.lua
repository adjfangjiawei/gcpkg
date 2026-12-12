-- zydis 4.1.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local fs = require("gcpkg.fs")
        local p = ctx.src .. "/CMakeLists.txt"
        local t = fs.read(p) or ""
        local u = t:gsub('target_link_libraries%("Zydis" PUBLIC "Zycore"%)',
                         'target_link_libraries("Zydis" PUBLIC Zycore::Zycore)')
        if u ~= t then fs.write(p, u) end
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Zydis" },
        binaries = {},
    },
}
