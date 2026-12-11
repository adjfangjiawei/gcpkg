-- elfutils 0.192 -- umbrella composing atomic elfutils-suite libraries.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "elfutils--sourceware", version = "0.192", license = "LGPL-3.0-or-later",
    homepage = "https://sourceware.org/elfutils/",
    description = "Modular elfutils umbrella composing atomic libelf and libdw",
    dependencies = { "elfutils--sourceware/libelf", "elfutils--sourceware/libdw" },
}
