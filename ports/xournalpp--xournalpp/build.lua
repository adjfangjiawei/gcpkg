-- xournalpp--xournalpp 1.3.8 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "xournalpp--xournalpp",
    version = "1.3.8",
    license = "GPL-2.0-or-later",
    homepage = "https://xournalpp.github.io",
    description = "Xournal++ handwriting notetaking and PDF annotation desktop application",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/xournalpp/xournalpp/tar.gz/refs/tags/v1.3.8",
        strip = 1,
    },
    dependencies = { "glib--gnome/core", "zlib--madler", "libxml2--gnome" },
    cmake = {
        defines = {
            ENABLE_CPPUNIT = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
