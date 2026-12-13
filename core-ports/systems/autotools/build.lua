-- systems/autotools -- pure build procedure (all static metadata in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        fs.write(util.join(rulesDir, "autotools.lua"), assert(fs.read(src), "missing " .. src))
        local fSrc = util.join(ctx.port_dir, "features.yaml")
        if fs.isfile(fSrc) then fs.write(util.join(rulesDir, "features.yaml"), assert(fs.read(fSrc))) end
        return { includes = {}, libdirs = {}, libs = {}, binaries = {}, defines = {}, link_flags = {} }
    end,
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
