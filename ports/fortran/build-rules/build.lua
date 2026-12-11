-- fortran/build-rules 1.0.0 -- versioned fpm build-system rule tool port.
-- Installs `share/gcpkg-rules/fpm.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "fortran/build-rules",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://fpm.fortran-lang.org",
    description = "Fortran Package Manager (fpm) build-system adapter rules (flang / gfortran)",
    abi_surface = "tool",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "fpm.lua"), data)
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
