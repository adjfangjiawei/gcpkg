-- libvorbis-enc 1.3.7 -- atomic libvorbis-suite vorbisenc component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "libvorbis--xiph/enc", version = "1.3.7", license = "BSD-3-Clause",
    homepage = "https://xiph.org/vorbis/",
    description = "libvorbis atomic encoding setup library",
    source = { url = "https://codeload.github.com/xiph/vorbis/tar.gz/refs/tags/v1.3.7", strip = 1 },
    dependencies = { "libvorbis--xiph/core" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "vorbis", "vorbisfile" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "vorbisenc" }, binaries = {} },
}
