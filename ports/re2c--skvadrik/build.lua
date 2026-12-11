-- re2c 4.1 -- fast regular-expression lexer generator for C/C++/Rust/Go/Zig.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "re2c--skvadrik",
    version = "4.1",
    license = "Public-Domain",
    homepage = "https://re2c.org",
    description = "Lexer generator producing fast deterministic finite automata in C/C++/Rust/Go/Zig",
    source = {
        url = "https://github.com/skvadrik/re2c/releases/download/4.1/re2c-4.1.tar.xz",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
