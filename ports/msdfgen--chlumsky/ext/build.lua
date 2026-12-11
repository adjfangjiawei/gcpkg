-- msdfgen-ext 1.12.1 -- atomic msdfgen FreeType/PNG/SVG extension library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "msdfgen--chlumsky/ext", version = "1.12.1", license = "MIT",
    homepage = "https://github.com/Chlumsky/msdfgen",
    description = "Atomic msdfgen-ext FreeType font & PNG/SVG loader library (depends on msdfgen-core, freetype, libpng)",
    source = { url = "https://codeload.github.com/Chlumsky/msdfgen/tar.gz/refs/tags/v1.12.1", strip = 1 },
    dependencies = { "msdfgen--chlumsky/core", "freetype", "libpng--pnggroup", "tinyxml2--leethomason" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        fs.rm(util.join(ctx.prefix, "lib", "libmsdfgen-core.a"))
        fs.rm(util.join(ctx.prefix, "lib", "libmsdfgen-core.so"))
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "msdfgen-ext" }, binaries = {} },
}
