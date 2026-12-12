-- Pure build procedure for llvm-project (unified host binary SDK / modular source umbrella).
-- All static metadata & subproject composition features live in features.yaml.
local external = require("gcpkg.build.external")
local toolchain = require("gcpkg.toolchain")

local spec = external.declare {
    sdk = {
        env = "GCPKG_LLVM_HOME",
        alt_env = { "LLVM_HOME", "LLVM_ROOT" },
        default = function()
            local roots = toolchain.llvm_roots()
            return roots[1]
        end,
        url = "https://apt.llvm.org/llvm.sh",
        installer = "wget https://apt.llvm.org/llvm.sh && chmod +x llvm.sh && sudo ./llvm.sh <version>",
        probe = { "bin/clang", "bin/clang++", "bin/llvm-ar" },
        includes = { "include" },
        libdirs = { "lib" },
        libs = {},
        binaries = { "bin" },
    },
}

local origBuild = spec.build
spec.build = function(ctx)
    local on = ctx.features and ctx.features.enabled or {}
    if not on["binary"] then
        return { meta = true, scope = "store", includes = {}, libdirs = {}, libs = {}, binaries = {} }
    end
    return origBuild(ctx)
end

return spec
