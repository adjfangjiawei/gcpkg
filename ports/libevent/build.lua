-- libevent 2.1.12 -- umbrella composing atomic libevent-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "libevent", version = "2.1.12", license = "BSD-3-Clause",
    homepage = "https://libevent.org/",
    description = "Modular libevent umbrella composing atomic core, extra, pthreads, and openssl libraries",
    dependencies = { "libevent-core--libevent", "libevent-extra--libevent", "libevent-pthreads--libevent", "libevent-openssl--libevent" },
}
