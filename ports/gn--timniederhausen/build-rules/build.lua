-- gn--timniederhausen/build-rules 1.0.0 -- versioned gn build-system rule tool port.
-- Installs `share/gcpkg-rules/gn.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "gn--timniederhausen/build-rules",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://gn.googlesource.com/gn",
    description = "GN + Ninja build-system adapter rules (args.gn, --export-compile-commands)",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "gn.lua"), data)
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
