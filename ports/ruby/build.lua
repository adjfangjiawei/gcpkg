-- ruby 3.4.2 -- Ruby programming language interpreter built from source.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "ruby",
    version = "3.4.2",
    license = "BSD-2-Clause OR Ruby",
    homepage = "https://www.ruby-lang.org",
    description = "Self-contained Ruby programming language interpreter tool port",
    source = {
        url = "https://cache.ruby-lang.org/pub/ruby/3.4/ruby-3.4.2.tar.xz",
        strip = 1,
    },
    dependencies = { "zlib--madler", "openssl", "libffi", "libyaml--yaml" },
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ruby" },
        binaries = { "@PREFIX@/bin" },
    },
}
