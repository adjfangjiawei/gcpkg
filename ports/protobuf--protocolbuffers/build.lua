-- protobuf 29.3 -- umbrella composing atomic protobuf-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "protobuf--protocolbuffers", version = "29.3", license = "BSD-3-Clause",
    homepage = "https://protobuf.dev/",
    description = "Modular Protobuf umbrella composing atomic protobuf-lite, protobuf-full, and protoc-tool",
    dependencies = { "protobuf-lite--protocolbuffers", "protobuf--protocolbuffers", "protoc-tool--protocolbuffers" },
}
