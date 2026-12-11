-- zydis 4.1.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "zydis--zyantific",
    version = "4.1.1",
    license = "MIT",
    homepage = "https://zydis.re",
    description = "Fast and lightweight x86/x86-64 disassembler and code generation library",
    source = {
        url = "https://codeload.github.com/zyantific/zydis/tar.gz/refs/tags/v4.1.1",
        strip = 1,
    },
    dependencies = { "zycore--zyantific" },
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
