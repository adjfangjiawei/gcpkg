-- cv-cuda 0.19.0 -- gcpkg port definition.
-- CV-CUDA needs the local CUDA toolkit ('nvidia' SDK port).


local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "cv-cuda--cvcuda",
    version = "0.19.0",
    description = "CV-CUDA GPU-accelerated computer vision operators",
    license = "Apache-2.0",
    homepage = "https://github.com/CVCUDA/CV-CUDA",
    source = {
        url = "https://codeload.github.com/CVCUDA/CV-CUDA/tar.gz/refs/tags/v0.19.0",
        sha256 = "8659124529341bdffeb11d88c2ed189a68d5817dd3f77a35248824dd29bd2fed",
        strip = 1,
    },
    dependencies = {
        "nvidia",
      },
    compat_ring = 3,
    driver_binding = "hard",
    cmake = {
        defines = {
            CMAKE_CUDA_COMPILER_FORCED = "TRUE",
            CMAKE_CUDA_COMPILER_WORKS = "TRUE",
            CMAKE_CUDA_FLAGS = "-allow-unsupported-compiler",
            CMAKE_CUDA_ARCHITECTURES = "80",
        },
        args = {},
    },
    exports = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        local libdirs = { "@LIBDIR@" }
        local ma = util.join(ctx.prefix, "lib", "x86_64-linux-gnu")
        if fs.isdir(ma) then libdirs[#libdirs + 1] = ma end
        local maArm = util.join(ctx.prefix, "lib", "aarch64-linux-gnu")
        if fs.isdir(maArm) then libdirs[#libdirs + 1] = maArm end
        return {
            includes = { "@PREFIX@/include" },
            libdirs = libdirs,
            libs = { "cvcuda", "nvcv_types" },
            binaries = {},
        }
    end,
}
