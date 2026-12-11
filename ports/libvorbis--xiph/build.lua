-- libvorbis 1.3.7 -- umbrella composing atomic libvorbis-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "libvorbis--xiph", version = "1.3.7", license = "BSD-3-Clause",
    homepage = "https://xiph.org/vorbis/",
    description = "Modular libvorbis umbrella composing atomic libvorbis-core, libvorbis-file, and libvorbis-enc",
    dependencies = { "libvorbis--xiph/core", "libvorbis--xiph/file", "libvorbis--xiph/enc" },
}
