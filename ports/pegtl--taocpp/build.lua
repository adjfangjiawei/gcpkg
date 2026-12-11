-- pegtl 3.2.8 -- header-only C++17 Parsing Expression Grammar Template Library.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "pegtl--taocpp",
    version = "3.2.8",
    license = "BSL-1.0",
    homepage = "https://github.com/taocpp/PEGTL",
    description = "Parsing Expression Grammar Template Library (C++17 header-only)",
    source = {
        url = "https://codeload.github.com/taocpp/PEGTL/tar.gz/refs/tags/3.2.8",
        strip = 1,
    },
    dependencies = {},
    header = {
        headers = { { src = "include/tao", dst = "tao" } },
        include = "tao/pegtl.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
