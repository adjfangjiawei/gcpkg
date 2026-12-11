-- protobuf/full 29.3 -- atomic protobuf full runtime library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "protobuf--protocolbuffers/full", version = "29.3", license = "BSD-3-Clause",
    homepage = "https://protobuf.dev/",
    description = "Protobuf atomic full runtime library (reflection, descriptors, JSON)",
    source = { url = "https://codeload.github.com/protocolbuffers/protobuf/tar.gz/refs/tags/v29.3", strip = 1 },
    dependencies = { "protobuf--protocolbuffers/lite", "abseil" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "protobuf-lite", "protoc" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "protobuf" }, binaries = {} },
}
