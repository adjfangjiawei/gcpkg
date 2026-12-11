-- libyuv 1899 -- atomic YUV conversion/scaling/rotation SIMD library (CLI in libyuv-cli).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "chromium/libyuv", version = "1899", license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/libyuv/libyuv/",
    description = "YUV color-space conversion, scaling, and rotation SIMD library (CLI in libyuv-cli)",
    source = { git = "https://chromium.googlesource.com/libyuv/libyuv", ref = "main" },
    dependencies = {}, cmake = { defines = {} },
    post_install = function(ctx)
        -- CLI tool yuvconvert is provided by atomic libyuv-cli.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
        local link = ctx.linkage and ctx.linkage() or "static"
        local libdir = util.join(ctx.prefix, "lib")
        if link == "static" then
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f:match("^libyuv%.so") then fs.rm(util.join(libdir, f)) end
            end
        elseif link == "shared" then
            fs.rm(util.join(libdir, "libyuv.a"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "yuv" }, binaries = {} },
}
