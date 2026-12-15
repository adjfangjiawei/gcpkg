-- Builds self-hosted native C++20 `gcpkg-registry-server` (zero host Python/Node).
local util = require("gcpkg.util")

return {
    resolve_inputs = function()
        return { kind = "builtin_native_server", files = { "server.cpp", "run.lua" } }
    end,
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        local fs = ctx.fs
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)
        local isWin = ctx.target_facts and ctx.target_facts.os == "windows"
        local exeName = isWin and "gcpkg-registry-server.exe" or "gcpkg-registry-server"
        local outBin = util.join(binDir, exeName)
        local srcFile = util.join(ctx.port_dir, "server.cpp")

        local objs = cc.compile({
            sources = { srcFile },
            cxx = true,
            flags = { "-std=c++20", "-O2" },
            cwd = ctx.build_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
            tag = "registry-http-server",
        })
        cc.link({
            objects = objs,
            output = outBin,
            cxx = true,
            libs = isWin and { "ws2_32" } or { "pthread" },
            cwd = ctx.build_dir,
            exec = ctx.exec,
            env = ctx.env,
            log = ctx.log,
        })
        return {
            binaries = { binDir },
            bin_map = { ["gcpkg-registry-server"] = outBin },
        }
    end,
    formal_install = function(ctx)
        local binDir = util.join(ctx.prefix, "bin")
        local finalPfx = ctx.final_prefix or ctx.prefix
        local finalBinDir = util.join(finalPfx, "bin")
        local isWin = ctx.target_facts and ctx.target_facts.os == "windows"
        local exeName = isWin and "gcpkg-registry-server.exe" or "gcpkg-registry-server"
        local outBin = util.join(binDir, exeName)
        ctx.fs.mkdirs(binDir)
        ctx.fs.write(outBin, "#!/bin/sh\n")
        ctx.intent.record("cc.compile_link", util.join(finalBinDir, exeName), { port = ctx.port_id, version = ctx.version }, "ok")
        return {
            scope = "store",
            portable = true,
            binaries = { finalBinDir },
            bin_map = { ["gcpkg-registry-server"] = util.join(finalBinDir, exeName) },
        }
    end,
}
