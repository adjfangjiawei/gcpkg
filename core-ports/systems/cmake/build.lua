-- Pure build procedure for systems/cmake (all static metadata in features.yaml).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local rulesDir = util.join(ctx.prefix, "share", "gcpkg-rules")
        fs.mkdirs(rulesDir)
        local src = util.join(ctx.port_dir, "rules.lua")
        fs.write(util.join(rulesDir, "cmake.lua"), assert(fs.read(src), "missing " .. src))
        local cvSrc = util.join(ctx.port_dir, "cmake_version.lua")
        if fs.isfile(cvSrc) then
            fs.write(util.join(rulesDir, "cmake_version.lua"), assert(fs.read(cvSrc), "missing " .. cvSrc))
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = {}, defines = {}, link_flags = {} }
    end,
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
