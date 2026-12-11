-- keyutils 1.6.3 -- zero-rebuild umbrella port aggregating atomic libkeyutils + keyutils-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "keyutils--kernel",
    version = "1.6.3",
    license = "GPL-2.0/LGPL-2.1",
    homepage = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git",
    description = "Linux kernel keyring suite (meta umbrella over libkeyutils + keyutils-cli)",
    dependencies = { "keyutils--kernel/lib" },
}
