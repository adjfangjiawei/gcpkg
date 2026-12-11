-- util-linux 2.40.2 -- umbrella composing atomic util-linux-suite libraries.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "util-linux", version = "2.40.2", license = "BSD-3-Clause",
    homepage = "https://github.com/util-linux/util-linux",
    description = "Modular util-linux umbrella composing atomic libuuid, libblkid, libmount, libsmartcols, and libfdisk",
    dependencies = { "libuuid--util-linux", "libblkid--util-linux", "libmount--util-linux", "libsmartcols--util-linux", "libfdisk--util-linux" },
}
