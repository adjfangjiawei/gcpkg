-- libwebp-demux 1.5.0 -- atomic libwebp-suite webpdemux component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "libwebp--webmproject/demux", version = "1.5.0", license = "BSD-3-Clause",
    homepage = "https://developers.google.com/speed/webp",
    description = "libwebp atomic animated WebP demuxer library",
    source = { url = "https://codeload.github.com/webmproject/libwebp/tar.gz/refs/tags/v1.5.0", strip = 1 },
    dependencies = { "libwebp--webmproject/core" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "sharpyuv", "webp", "webpmux", "webpdecoder" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "webpdemux" }, binaries = {} },
}
