-- ippicv -- Intel IPPICV (OpenCV 3rdparty prebuilt SIMD vision primitives).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "ippicv--opencv",
    version = "2021.12.0",
    license = "Proprietary",
    homepage = "https://github.com/opencv/opencv_3rdparty",
    description = "Intel Integrated Performance Primitives for OpenCV (IPPICV)",
    abi_surface = "c",
    source = {
        url = "https://raw.githubusercontent.com/opencv/opencv_3rdparty/7f55c0c26be418d494615afca152de8562e99f71/ippicv/ippicv_2021.12.0_lnx_intel64_20240425_general.tgz",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir); fs.mkdirs(libdir)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", incdir }, { log = ctx.log })
        ctx.exec({ "cp", "-a", util.join(ctx.src, "lib", "intel64") .. "/.", libdir }, { log = ctx.log })
        return { includes = { incdir }, libdirs = { libdir }, libs = { "ippicv" } }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ippicv" },
    },
}
