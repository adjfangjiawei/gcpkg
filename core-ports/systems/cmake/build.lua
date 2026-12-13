-- Pure build procedure for systems/cmake (all static metadata in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        fs.write(util.join(rulesDir, "cmake.lua"), assert(fs.read(src), "missing " .. src))
        for _, extra in ipairs({ "cmake_version.lua", "no_probe.yaml", "features.yaml" }) do
            local extraSrc = util.join(ctx.port_dir, extra)
            if fs.isfile(extraSrc) then
                fs.write(util.join(rulesDir, extra), assert(fs.read(extraSrc), "missing " .. extraSrc))
            end
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = {}, defines = {}, link_flags = {} }
    end,
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
