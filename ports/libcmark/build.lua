-- libcmark 0.31.1 -- atomic CommonMark C parsing & rendering library (no CLI executable).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "libcmark",
    version = "0.31.1",
    license = "BSD-2-Clause",
    homepage = "https://github.com/commonmark/cmark",
    description = "Atomic CommonMark C Markdown parser/renderer library (no CLI binary)",
    source = {
        url = "https://codeload.github.com/commonmark/cmark/tar.gz/refs/tags/0.31.1",
        strip = 1,
    },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        fs.rm(util.join(ctx.prefix, "bin"))
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cmark" },
        binaries = {},
    },
}
