-- libwebp-sharpyuv 1.5.0 -- atomic libwebp-suite sharpyuv component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "libwebp--webmproject/sharpyuv", version = "1.5.0", license = "BSD-3-Clause",
    homepage = "https://developers.google.com/speed/webp",
    description = "libwebp atomic SharpYUV RGB-to-YUV converter library",
    source = { url = "https://codeload.github.com/webmproject/libwebp/tar.gz/refs/tags/v1.5.0", strip = 1 },
    dependencies = {  },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "webp", "webpdemux", "webpmux", "webpdecoder" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "sharpyuv" }, binaries = {} },
}
