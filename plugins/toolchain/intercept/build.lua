-- Build hardened native `gcpkg-intercept` binary strictly via `plugins/systems/cc[bootstrap]`
-- (atomically split out from pure Lua `plugins/toolchain/compdb` — Boundary #60 & §8.11 Contract 4).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local fs = ctx.fs
        local cc = ctx.use("plugins/systems/cc")
        local srcCpp = util.join(ctx.port_dir, "src", "InterceptMain.cpp")
        local binDir = util.join(ctx.prefix, "bin")
        local isWin = (util.path_sep() == ";")
        local outBin = util.join(binDir, isWin and "gcpkg-intercept.exe" or "gcpkg-intercept")
        fs.mkdirs(binDir)
        cc.build_executable(ctx, {
            sources = { srcCpp },
            output = outBin,
            std = "c++17",
            cxx = true,
        })
        ctx.install_plugin_files({ "plugin.lua" })
        local binName = isWin and "gcpkg-intercept.exe" or "gcpkg-intercept"
        return {
            plugin_entry = "share/gcpkg/plugin.lua",
            binaries = { "bin" },
            bin_map = { ["gcpkg-intercept"] = "bin/" .. binName },
        }
    end,

    formal_install = function(ctx)
        local isWin = (ctx.target_facts and ctx.target_facts.os == "windows")
        local binName = isWin and "gcpkg-intercept.exe" or "gcpkg-intercept"
        if ctx.intent and ctx.intent.record then
            ctx.intent.record("compile_executable", {
                target = binName,
                source = "src/InterceptMain.cpp",
                std = "c++17",
            })
        end
        return {
            plugin_entry = "share/gcpkg/plugin.lua",
            binaries = { "bin" },
            bin_map = { ["gcpkg-intercept"] = "bin/" .. binName },
        }
    end,
}
