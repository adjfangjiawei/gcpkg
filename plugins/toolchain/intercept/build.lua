-- Build hardened native `gcpkg-intercept` binary strictly via `plugins/systems/cc[bootstrap]`
-- (atomically split out from pure Lua `plugins/toolchain/compdb` — Boundary #60 & §8.11 Contract 4).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = { "plugin.lua", "src/InterceptMain.cpp" } }
    end,

    build = function(ctx)
        local fs = ctx.fs
        local cc = ctx.use("plugins/systems/cc")
        local srcCpp = util.join(ctx.port_dir, "src", "InterceptMain.cpp")
        local binDir = util.join(ctx.prefix, "bin")
        local isWin = (util.path_sep() == ";")
        local binName = isWin and "gcpkg-intercept.exe" or "gcpkg-intercept"
        local outBin = util.join(binDir, binName)
        fs.mkdirs(binDir)
        cc.executable({
            sources = { srcCpp },
            output = outBin,
            std = "c++17",
            cxx = true,
            cwd = ctx.port_dir,
            build_dir = ctx.build_dir,
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
        })
        ctx.install_plugin_files({ "plugin.lua" })
        return {
            plugin_entry = "plugin.lua",
            binaries = { "bin" },
            bin_map = { ["gcpkg-intercept"] = util.join(ctx.final_prefix or ctx.prefix, "bin", binName) },
        }
    end,

    formal_install = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local isWin = (ctx.target_facts and ctx.target_facts.os == "windows")
        local binName = isWin and "gcpkg-intercept.exe" or "gcpkg-intercept"
        local outBin = util.join(ctx.prefix, "bin", binName)
        ctx.fs.mkdirs(util.dirname(outBin))
        ctx.fs.write(outBin, "#!/bin/sh\n# virtual gcpkg-intercept\n")
        ctx.install_plugin_files({ "plugin.lua" })
        ctx.intent.record("compile.executable", binName, {
            port = ctx.port_id,
            builder = cc and cc.name,
            source = "src/InterceptMain.cpp",
            std = "c++17",
        }, "ok")
        return {
            scope = "store",
            portable = true,
            plugin_entry = "plugin.lua",
            binaries = { util.join(ctx.final_prefix, "bin") },
            bin_map = { ["gcpkg-intercept"] = util.join(ctx.final_prefix, "bin", binName) },
        }
    end,
}
