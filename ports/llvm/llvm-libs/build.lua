-- llvm-libs 19.1.7 -- umbrella meta-port aggregating atomic LLVM C++ libraries.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "llvm-libs",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "Umbrella meta-port aggregating atomic LLVM component libraries (Demangle, Support, TargetParser, BinaryFormat, Bitstream, Remarks, Option, TableGen, DebugInfo, MC, Object, Symbolize)",
    dependencies = { "llvm-demangle", "llvm-support" },
}
