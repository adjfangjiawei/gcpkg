-- nvidia 12.8 -- gcpkg port definition.
-- Version string is a placeholder for the store key; the real version is whatever $GCPKG_NVIDIA_HOME (or $CUDA_HOME, or /usr/local/cuda) points at.


local external = require("gcpkg.build.external")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return external.declare {
    sdk = {
        env = "GCPKG_NVIDIA_HOME",
        default = "/usr/local/cuda",
        url = "https://developer.nvidia.com/cuda-downloads",
        description = "NVIDIA CUDA Toolkit / driver platform",
        alt_env = {
            "CUDA_HOME",
            "CUDA_PATH",
        },
        probe = {
            "include/cuda_runtime.h",
        },
        includes = {
            "include",
        },
        libdirs = function(root)
            local dirs = {}
            local hasRealDriver = false
            -- Managed host NVIDIA driver runtime directories (WSL2 & Linux) so
            -- `libcuda.so.1` and `libnvcuvid.so.1` flow strictly through the
            -- `nvidia` port manifest rather than penetrating unmanaged host paths
            -- or getting shadowed by `lib64/stubs/libcuda.so`.
            for _, drvDir in ipairs({ "/usr/lib/wsl/lib", "/usr/lib/x86_64-linux-gnu", "/usr/lib64" }) do
                if fs.isfile(util.join(drvDir, "libcuda.so.1")) then
                    dirs[#dirs + 1] = drvDir
                    hasRealDriver = true
                    break
                end
            end
            dirs[#dirs + 1] = "lib64"
            dirs[#dirs + 1] = "lib"
            if not hasRealDriver then
                dirs[#dirs + 1] = "lib64/stubs"
            end
            return dirs
        end,
        binaries = {
            "bin",
        },
        libs = {
            "cudart",
            "cuda",
            "nvidia-ml",
        },
    },
}
