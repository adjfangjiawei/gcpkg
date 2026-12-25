-- Umbrella convenience package for ports/nlohmann-json--nlohmann (meta_only aggregation).
local util = require("gcpkg.util")

local function stage_meta(ctx)
    local metaDir = util.join(ctx.prefix, "share", "gcpkg")
    if ctx.fs.mkdirs then ctx.fs.mkdirs(metaDir) end
    ctx.fs.write(util.join(metaDir, "umbrella.txt"),
        "ports/nlohmann-json--nlohmann " .. tostring(ctx.version or "") .. string.char(10))
end

return {
    resolve_inputs = function(ctx)
        return { version = ctx.version }
    end,
    build = function(ctx)
        stage_meta(ctx)
        return { meta_only = true, includes = {}, libdirs = {}, libs = {}, binaries = {} }
    end,
    formal_install = function(ctx)
        stage_meta(ctx)
        return { meta_only = true, includes = {}, libdirs = {}, libs = {}, binaries = {} }
    end,
}
