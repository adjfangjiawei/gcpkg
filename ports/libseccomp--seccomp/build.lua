-- Linux seccomp filter library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    name = "libseccomp--seccomp",
    version = "2.6.0",
    description = "Linux seccomp filter library (CLI in libseccomp-cli)",
    license = "LGPL-2.1",
    homepage = "https://github.com/seccomp/libseccomp",
    source = {
        url = "https://github.com/seccomp/libseccomp/releases/download/v2.6.0/libseccomp-2.6.0.tar.gz",
        sha256 = "83b6085232d1588c379dc9b9cae47bb37407cf262e6e74993c61ba72d2a784dc",
        strip = 1,
    },
    dependencies = {},
    autotools = {
        args = {},
    },
    post_install = function(ctx)
        -- CLI tool scmp_sys_resolver is split into libseccomp-cli.
        local bindir = util.join(ctx.prefix, "bin")
        if fs.isdir(bindir) then fs.rm(bindir) end
    end,
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "seccomp" }
    },
}
