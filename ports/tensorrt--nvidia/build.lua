-- tensorrt--nvidia 11.5 -- external SDK / application registry port.
local external = require("gcpkg.build.external")

return external.declare {
    sdk = {
        env = "GCPKG_TENSORRT_HOME",
        alt_env = { "TENSORRT_ROOT", "TRT_ROOT" },
        default = "/usr/local/tensorrt",
        url = "https://developer.nvidia.com/tensorrt-download",
        description = "NVIDIA TensorRT high-performance deep learning inference SDK",
        probe = { "include/NvInfer.h" },
        includes = { "include" },
        libdirs = { "lib", "lib64" },
        binaries = { "bin" },
        libs = { "nvinfer", "nvinfer_plugin", "nvonnxparser" },
    },
}
