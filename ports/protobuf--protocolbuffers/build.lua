-- protobuf 29.3 -- umbrella composing atomic protobuf components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "protobuf--protocolbuffers", version = "29.3", license = "BSD-3-Clause",
    homepage = "https://protobuf.dev/",
    description = "Modular Protobuf umbrella composing atomic lite, full, and protoc components",
    dependencies = { "protobuf--protocolbuffers/lite", "protobuf--protocolbuffers/full", "protobuf--protocolbuffers/protoc" },
}
