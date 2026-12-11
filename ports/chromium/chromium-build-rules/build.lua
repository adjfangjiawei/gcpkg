-- chromium-build-rules 1.0.0 -- build-helper port providing Chromium GN component rules.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "chromium-build-rules",
    version = "1.0.0",
    license = "0BSD",
    homepage = "https://www.chromium.org",
    description = "Reusable gcpkg Lua build rules for atomic Chromium/ANGLE GN component ports",
    dependencies = {},
    build = function(ctx)
        local dstDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(dstDir)
        local srcRule = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(srcRule), "chromium-build-rules: rules.lua missing")
        fs.write(util.join(dstDir, "chromium.lua"), data)
        return {
            scope = "store",
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
}
