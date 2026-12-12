-- Pure build procedure for chromium/build-rules (all static metadata lives in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local dstDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(dstDir)
        local srcRule = util.join(ctx.port_dir, "rules.lua")
        local data = assert(fs.read(srcRule), "chromium/build-rules: rules.lua missing")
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
