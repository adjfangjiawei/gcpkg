-- flatbuffers 24.3.25 -- gcpkg port definition.
-- FlatBuffers serialization; flatc/tests off.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flatbuffers",
    version = "24.3.25",
    license = "Apache-2.0",
    homepage = "https://github.com/google/flatbuffers",
    description = "Memory-efficient serialization library",
    source = {
        url = "https://codeload.github.com/google/flatbuffers/tar.gz/refs/tags/v24.3.25",
        sha256 = "4157c5cacdb59737c5d627e47ac26b140e9ee28b1102f812b36068aab728c1ed",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "flatbuffers",
      },
      binaries = {},
    },
}
