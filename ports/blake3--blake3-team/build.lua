-- blake3 1.8.2 -- gcpkg port definition.
-- BLAKE3 C build lives in the c/ subdir (cmake.source).

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        source = "c",
        -- Explicit results, like ports/sdl3/build.lua: the only probes are two
        -- check_cxx_symbol_exists calls; clang-23 uses libstdc++ here.
        defines = { CMAKE_C_STANDARD = "99" },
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
        "blake3",
      },
      binaries = {},
    },
}
