-- LLVM/Clang unified port: supports both binary toolchain (default, external/apt.llvm.org)
-- and source-built modular atomic LLVM libraries (`--feature llvm:source` / `llvm@19.1.7[source]`).
-- Both modes coexist side by side in the same store with distinct variant keys.
local external = require("gcpkg.build.external")
local toolchain = require("gcpkg.toolchain")

local spec = external.declare {
    name = "llvm",
    version = "system",
    description = "LLVM/Clang toolchain & libraries (unified binary/source port; select via features binary|source)",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    dependencies = {},
    sdk = {
        env = "GCPKG_LLVM_HOME",
        alt_env = { "LLVM_HOME", "LLVM_ROOT" },
        -- Auto-detect /usr/lib/llvm-N (or /opt/llvm-N) when no env is set.
        -- This is a function so `check` / `externals` stay purely static.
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
    if ctx.features and ctx.features.enabled and ctx.features.enabled["source"] then
        -- Source mode composes already-installed atomic LLVM source components
        -- (reusing cached manifests with zero duplicate builds or conflicts).
        return {
            meta = true,
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end
    return origBuild(ctx)
end

return spec
