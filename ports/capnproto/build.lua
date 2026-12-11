-- capnproto 1.1.0 -- zero-rebuild umbrella meta port composing atomic kj + capnp ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "capnproto",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://capnproto.org",
    description = "Umbrella meta port composing atomic kj-core, kj-async, capnp-core, capnp-rpc, and capnp-json (zero rebuild)",
    dependencies = { "capnproto/kj-core", "capnproto/capnp-core" },
}
