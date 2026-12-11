-- dlang/build-rules 1.0.0 -- versioned dub build-system rule tool port.
-- Installs `share/gcpkg-rules/dub.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "dlang/build-rules",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://dub.pm",
    description = "D Language DUB build-system adapter rules (prefers LDC2+LLD or DMD, isolated DUB_HOME)",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "dub.lua"), data)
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
