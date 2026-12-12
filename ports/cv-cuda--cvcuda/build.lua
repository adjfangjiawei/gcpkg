-- cv-cuda 0.19.0 -- gcpkg port definition.
-- CV-CUDA needs the local CUDA toolkit ('nvidia' SDK port).


local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
