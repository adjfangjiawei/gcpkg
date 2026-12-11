-- dlang 1.43.0 -- D Language toolchain umbrella (LDC2 LLVM compiler + DUB + build-rules).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "dlang",
    version = "1.43.0",
    license = "BSL-1.0",
    homepage = "https://dlang.org",
    description = "D Programming Language umbrella (LDC2 LLVM compiler, DUB, and dub build-rules)",
    dependencies = { "dlang/ldc", "dlang/build-rules" },
}
