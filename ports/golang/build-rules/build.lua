-- golang/build-rules 1.0.0 -- versioned go build-system rule tool port.
-- Installs `share/gcpkg-rules/go.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "golang/build-rules",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://go.dev",
    description = "Go build-system adapter rules (isolated GOCACHE/GOMODCACHE, bin/c-archive/c-shared)",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "go.lua"), data)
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
