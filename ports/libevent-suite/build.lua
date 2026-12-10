-- libevent-suite 2.1.12 -- umbrella composing atomic libevent-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "libevent-suite", version = "2.1.12", license = "BSD-3-Clause",
    homepage = "https://libevent.org/",
    description = "Modular libevent umbrella composing atomic core, extra, pthreads, and openssl libraries",
    dependencies = { "libevent-core", "libevent-extra", "libevent-pthreads", "libevent-openssl" },
}
