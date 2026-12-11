-- blend2d master -- gcpkg port definition (tracks upstream master in lockstep with asmjit).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "blend2d",
    version = "master",
    license = "Zlib",
    homepage = "https://blend2d.com",
    description = "2D Vector Graphics Engine Powered by a JIT Compiler (AsmJit)",
    source = {
        url = "https://codeload.github.com/blend2d/blend2d/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = { "asmjit" },
    cmake = {
        defines = function()
            local arch = gcpkg.sys.arch()
            return {
                CMAKE_CXX_STANDARD = "20",
                BLEND2D_TARGET_ARCH_X86_64 = (arch == "x86_64" or arch == "amd64") and "1" or "0",
                BLEND2D_TARGET_ARCH_AARCH64 = (arch == "aarch64" or arch == "arm64") and "1" or "0",
                BLEND2D_TARGET_ARCH_X86 = (arch == "x86" or arch == "i386" or arch == "i686") and "1" or "0",
                BLEND2D_TARGET_ARCH_AARCH32 = (arch == "arm" or arch == "armv7l") and "1" or "0",
            }
        end,
    },
    exports = function(ctx)
        return {
            includes = { "@PREFIX@/include" },
            libdirs = { "@LIBDIR@" },
            libs = { "blend2d" },
            defines = ctx.features.enabled["static"] and { "BL_STATIC" } or {},
            link_flags = { "-lpthread", "-lm" },
            binaries = {},
        }
    end,
}
