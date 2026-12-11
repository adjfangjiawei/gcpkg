-- flatc 24.3.25 -- atomic FlatBuffers schema compiler CLI tool.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.cmake {
    name = "flatbuffers--google/flatc",
    version = "24.3.25",
    license = "Apache-2.0",
    homepage = "https://github.com/google/flatbuffers",
    description = "Atomic FlatBuffers schema compiler (flatc CLI)",
    source = {
        url = "https://codeload.github.com/google/flatbuffers/tar.gz/refs/tags/v24.3.25",
        sha256 = "4157c5cacdb59737c5d627e47ac26b140e9ee28b1102f812b36068aab728c1ed",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {
            FLATBUFFERS_BUILD_FLATLIB = "OFF",
            FLATBUFFERS_BUILD_SHAREDLIB = "OFF",
            FLATBUFFERS_BUILD_FLATC = "ON",
            FLATBUFFERS_BUILD_TESTS = "OFF",
        },
        args = {},
    },
    post_install = function(ctx)
        -- Headers belong exclusively to libflatbuffers to avoid file overlap.
        if fs.isdir(ctx.prefix .. "/include") then
            fs.rm(ctx.prefix .. "/include")
        end
    end,
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
