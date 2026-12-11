-- ml-inference-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "ml-inference-suite--ggml-org",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://github.com/ggml-org/llama.cpp",
    description = "Modular umbrella bundle for on-device ML/AI inference and vector search (hnswlib, nanoflann, eigen, openblas, ncnn, llama-cpp, whisper-cpp)",
    dependencies = {  },
}
