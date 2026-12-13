-- re2c 4.1 -- fast regular-expression lexer generator for C/C++/Rust/Go/Zig.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
