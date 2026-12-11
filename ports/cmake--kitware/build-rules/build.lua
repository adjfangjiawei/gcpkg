-- cmake--kitware/build-rules 1.0.0 -- versioned cmake build-system rule tool port.
-- Installs `share/gcpkg-rules/cmake.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "cmake--kitware/build-rules",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://cmake.org",
    description = "CMake build-system adapter rules (no-try-compile, compdb, Ninja auto, budget)",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "cmake.lua"), data)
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
