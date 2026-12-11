-- ocaml/build-rules 1.0.0 -- versioned dune build-system rule tool port.
-- Installs `share/gcpkg-rules/dune.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "ocaml/build-rules",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://dune.build",
    description = "OCaml Dune build-system adapter rules (isolated _build dir, release profile, prefix install)",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "dune.lua"), data)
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
