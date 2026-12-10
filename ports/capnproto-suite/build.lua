-- capnproto-suite 1.1.0 -- umbrella composing atomic capnproto-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "capnproto-suite", version = "1.1.0", license = "MIT",
    homepage = "https://capnproto.org/",
    description = "Modular Cap'n Proto umbrella composing atomic kj-core, kj-async, capnp-core, capnp-rpc, and capnp-json",
    dependencies = { "kj-core", "kj-async", "capnp-core", "capnp-rpc", "capnp-json" },
}
