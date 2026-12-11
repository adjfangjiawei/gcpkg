-- meson--mesonbuild/build-rules 1.0.0 -- versioned meson build-system rule tool port.
-- Installs `share/gcpkg-rules/meson.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "meson--mesonbuild/build-rules",
    version = "1.0.0",
    license = "Apache-2.0",
    homepage = "https://mesonbuild.com",
    description = "Meson build-system adapter rules (native/cross files, WSL mtime shim, compdb)",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "meson.lua"), data)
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
