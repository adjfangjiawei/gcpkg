-- zig--ziglang/build-rules 1.0.0 -- versioned zig build-system rule tool port.
-- Installs `share/gcpkg-rules/zig.lua` so the gcpkg microkernel stays
-- minimal and build-system adapters evolve independently as versioned ports.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "zig--ziglang/build-rules",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://ziglang.org",
    description = "Zig build-system adapter rules (isolated ZIG_GLOBAL_CACHE_DIR, optimize modes)",
    dependencies = {},
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(src), "missing " .. src)
        fs.write(util.join(rulesDir, "zig.lua"), data)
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
