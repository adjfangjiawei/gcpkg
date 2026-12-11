-- opencv-objdetect 4.10.0 -- atomic OpenCV objdetect module port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "opencv/objdetect",
    version = "4.10.0",
    license = "Apache-2.0",
    homepage = "https://opencv.org",
    description = "OpenCV atomic objdetect Cascade, HOG, QR/ArUco, and face detection module",
    source = {
        url = "https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.10.0",
        strip = 1,
    },
    dependencies = { "opencv/calib3d" },
    cmake = {
        generator = "Ninja",
        defines = { CMAKE_INSTALL_LIBDIR = "lib" },
    },
    post_install = function(ctx)
        -- Prune lower-layer OpenCV module libraries/headers already owned by atomic dependency ports
        for _, m in ipairs({ "core", "flann", "imgproc", "features2d", "calib3d" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "libopencv_" .. m .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "opencv4", "opencv2", m))
            fs.rm(util.join(ctx.prefix, "include", "opencv4", "opencv2", m .. ".hpp"))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/opencv4" },
        libdirs = { "@LIBDIR@" },
        libs = { "opencv_objdetect" },
        binaries = {},
    },
}
