-- Pure build procedure for chromium/src (all static metadata lives in features.yaml).
-- Reuses GCPKG_CHROMIUM_SRC if already checked out locally, or fetches via depot-tools `fetch --nohooks chromium`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local envSrc = (ctx.env and ctx.env.GCPKG_CHROMIUM_SRC) or ""
        if envSrc ~= "" and fs.isdir(envSrc) then
            fs.mkdirs(ctx.prefix)
            fs.symlink(envSrc, util.join(ctx.prefix, "src"))
            return { includes = { envSrc }, libdirs = {}, libs = {}, binaries = {} }
        end
        local noHistory = ctx.option("no_history", true)
        local cmd = { "fetch", "--nohooks" }
        if noHistory then cmd[#cmd + 1] = "--no-history" end
        cmd[#cmd + 1] = "chromium"
        fs.mkdirs(ctx.prefix)
        ctx.exec(cmd, { cwd = ctx.prefix, log = ctx.log, env = ctx.env })
        return {
            includes = { util.join(ctx.prefix, "src") },
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
}
