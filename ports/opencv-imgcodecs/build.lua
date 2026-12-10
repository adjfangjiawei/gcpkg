-- opencv-imgcodecs 4.10.0 -- atomic modular OpenCV component port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "opencv-imgcodecs",
    version = "4.10.0",
    license = "Apache-2.0",
    homepage = "https://opencv.org",
    description = "OpenCV image I/O codecs module",
    source = {
        url = "https://codeload.github.com/opencv/opencv/tar.gz/refs/tags/4.10.0",
        strip = 1,
    },
    dependencies = { "zlib", "libpng", "libjpeg-turbo" },
    cmake = { defines = { CMAKE_INSTALL_LIBDIR = "lib" } },
    exports = {
        includes = { "@PREFIX@/include/opencv4" },
        libdirs = { "@LIBDIR@" },
        libs = { "opencv_imgcodecs", "opencv_imgproc", "opencv_core" },
        binaries = {},
    },
}
