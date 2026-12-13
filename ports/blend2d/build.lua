-- blend2d master -- gcpkg port definition (tracks upstream master in lockstep with asmjit).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local arch = (ctx and ctx.target_facts and ctx.target_facts.arch) or "x86_64"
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
