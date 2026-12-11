-- patchelf 0.18.0 -- ELF dynamic linker and RPATH modification tool.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "patchelf--nixos",
    version = "0.18.0",
    license = "GPL-3.0-or-later",
    homepage = "https://github.com/NixOS/patchelf",
    description = "Utility to modify dynamic linker and RPATH of ELF executables and libraries",
    source = {
        url = "https://github.com/NixOS/patchelf/releases/download/0.18.0/patchelf-0.18.0.tar.gz",
        strip = 1,
    },
    dependencies = {},
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}
