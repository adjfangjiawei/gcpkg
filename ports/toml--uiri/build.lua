-- PyPI `toml` 0.10.2 -- demonstrates recipe.python / gcpkg.build.python.
-- Depends on the CPython tool port, so `python3` on PATH is OUR python, and
-- the package installs into <prefix>/lib/python3/site-packages (the path
-- dependency_env() exports as PYTHONPATH for downstream ports).
local recipe = require("gcpkg.recipe")
return recipe.python {
    python = { mode = "pip", python = "python3", args = {} },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
