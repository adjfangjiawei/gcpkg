-- llama-suite -- umbrella meta-port composing ggml + llama-cpp + whisper-cpp.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "llama-suite--ggml-org",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://github.com/ggml-org",
    description = "GGML inference ecosystem umbrella (ggml tensor core + llama-cpp + whisper-cpp)",
    dependencies = { "ggml--ggml-org" },
}
