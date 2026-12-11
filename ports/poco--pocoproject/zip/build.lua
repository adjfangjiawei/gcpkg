-- poco-zip 1.14.1 -- atomic Poco C++ library component port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "poco--pocoproject/zip",
    version = "1.14.1",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Poco Zip archive compression/decompression component (atomic)",
    source = {
        url = "https://codeload.github.com/pocoproject/poco/tar.gz/refs/tags/poco-1.14.1-release",
        strip = 1,
    },
    dependencies = { "zlib--madler", "expat--libexpat" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoZip", "PocoXML", "PocoFoundation" },
        binaries = {},
    },
}
