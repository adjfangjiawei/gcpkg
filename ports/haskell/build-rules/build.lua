-- haskell/build-rules 1.0.0 -- versioned cabal build-system rule tool port.
-- Installs `share/gcpkg-rules/cabal.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "haskell/build-rules",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://www.haskell.org/cabal/",
    description = "Haskell Cabal build-system adapter rules (isolated CABAL_DIR, LLD linker wiring)",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "cabal.lua"), data)
        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
            defines = {},
            link_flags = {},
        }
    end,
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
