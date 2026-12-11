-- liblzfse 1.0 -- atomic Apple LZFSE compression C library ONLY.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "liblzfse--lzfse",
    version = "1.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/lzfse/lzfse",
    description = "Apple LZFSE compression library (atomic C library)",
    source = {
        url = "https://codeload.github.com/lzfse/lzfse/tar.gz/refs/tags/lzfse-1.0",
        sha256 = "cf85f373f09e9177c0b21dbfbb427efaedc02d035d2aade65eb58a3cbf9ad267",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {}, args = {} },
    post_install = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lzfse" },
        binaries = {},
    },
}
