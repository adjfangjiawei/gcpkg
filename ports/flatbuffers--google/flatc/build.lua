-- flatc 24.3.25 -- atomic FlatBuffers schema compiler CLI tool.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

return recipe.cmake {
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
