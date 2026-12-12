-- Pure build procedure for meson--mesonbuild/build-rules (all static metadata in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        fs.write(util.join(rulesDir, "meson.lua"), assert(fs.read(src), "missing " .. src))
        return { includes = {}, libdirs = {}, libs = {}, binaries = {}, defines = {}, link_flags = {} }
    end,
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
