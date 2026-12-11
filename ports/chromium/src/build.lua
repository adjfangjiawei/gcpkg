-- chromium-src -- shared Chromium source tree provider for all atomic chromium-* component ports.
-- Reuses GCPKG_CHROMIUM_SRC if already checked out locally, or fetches via depot-tools `fetch --nohooks chromium`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "chromium/src",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Shared Chromium source tree provider (GCPKG_CHROMIUM_SRC or depot-tools fetch) for atomic chromium-* ports",
    dependencies = { "chromium/depot-tools" },
    build = function(ctx)
        local envSrc = gcpkg.sys.getenv("GCPKG_CHROMIUM_SRC") or ""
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
