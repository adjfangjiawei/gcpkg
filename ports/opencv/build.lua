-- opencv 5.1.0 -- gcpkg port definition.
-- Core/imgproc/imgcodecs only; codecs come from bundled upstream sources.
-- License files are installed under share/doc/opencv by gcpkg.r20.
local recipe = require("gcpkg.recipe")
local r20 = require("gcpkg.r20")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return recipe.cmake {
    name = "opencv",
    version = "5.1.0",
    license = "Apache-2.0",
    homepage = "https://opencv.org/",
    description = "OpenCV core/imgproc/imgcodecs with bundled source-built codec libraries",
    source = { url = "https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/5.1.0", sha256 = "638c1dae7e37e45afea21aa217dc667ad7cf57acc66cdf652c074f1e0e5ad6d2", strip = 1 },
    dependencies = {},
    pre_build = function(ctx) r20.restrict_pkgconfig(ctx) end,
    cmake = {
        generator = "Ninja",
        defines = { CMAKE_INSTALL_LIBDIR = "lib" },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", function(ctx)
            local out = {}
            for _, d in ipairs({ "opencv4", "opencv5" }) do
                local p = util.join(ctx.prefix, "include", d)
                if fs.isdir(p) then out[#out + 1] = p end
            end
            return out
        end },
        libdirs = { "@LIBDIR@" },
        libs = { function(ctx)
            local libdir = util.join(ctx.prefix, "lib")
            if not fs.isdir(libdir) then libdir = util.join(ctx.prefix, "lib64") end
            local out, seen = {}, {}
            for _, entry in ipairs(fs.listdir(libdir) or {}) do
                local name = entry:match("^lib(opencv_[^%.]+)%.a$") or entry:match("^lib(opencv_[^%.]+)%.so$")
                if name and not seen[name] then
                    seen[name] = true
                    out[#out + 1] = name
                end
            end
            table.sort(out)
            if #out > 0 then return out end
            return { "opencv_core", "opencv_imgproc", "opencv_imgcodecs" }
        end },
        binaries = {},
        link_flags = { "-lz", "-ljpeg", "-lpng16", "-ldl", "-lpthread", "-lm" },
    },
    post_install = function(ctx) r20.license(ctx, { "LICENSE" }) end,
}
