-- opencv-features2d 4.10.0 -- atomic modular OpenCV component port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "opencv-features2d",
    version = "4.10.0",
    license = "Apache-2.0",
    homepage = "https://opencv.org",
    description = "OpenCV 2D feature detection and matching module",
    source = {
        url = "https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.10.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = { CMAKE_INSTALL_LIBDIR = "lib" } },
    exports = {
        includes = { "@PREFIX@/include/opencv4" },
        libdirs = { "@LIBDIR@" },
        libs = { "opencv_features2d", "opencv_flann", "opencv_imgproc", "opencv_core" },
        binaries = {},
    },
}
