-- detour-tilecache 1.6.0 -- atomic compiled component of RecastNavigation.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local fs = ctx.fs
        local _spec = (function()
return {
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir); fs.mkdirs(libdir)
        local modInc = util.join(ctx.src, "DetourTileCache", "Include")
        local modSrc = util.join(ctx.src, "DetourTileCache", "Source")
        local bt = ctx.build_type and ctx.build_type() or "Release"
        local optFlag = (bt == "Debug") and "-O0" or "-O2"
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local extraArgs = ctx.all_args and ctx.all_args() or {}
        local objs = {}
        for _, f in ipairs(fs.listdir(modSrc) or {}) do
            if f:match("%.cpp$") then
                local obj = util.join(ctx.build_dir, (f:gsub("%.cpp$", ".o")))
                local cmd = { ctx.compiler.wrapper_cxx, "-c", optFlag, "-fPIC", "-std=c++11", "-I", modInc }
                for _, inc in ipairs(ctx.includes or {}) do cmd[#cmd + 1] = "-I"; cmd[#cmd + 1] = inc end
                for _, a in ipairs(extraArgs) do cmd[#cmd + 1] = a end
                cmd[#cmd + 1] = util.join(modSrc, f)
                cmd[#cmd + 1] = "-o"; cmd[#cmd + 1] = obj
                ctx.record({ directory = modSrc, file = util.join(modSrc, f), arguments = cmd, output = obj, tag = ctx.key })
                ctx.exec(cmd, { cwd = modSrc, log = ctx.log })
                objs[#objs + 1] = obj
            end
        end
        if linkage == "shared" then
            ctx.exec(util.concat({ ctx.compiler.wrapper_cxx, "-shared", "-o", util.join(libdir, "libDetourTileCache.so") }, objs),
                     { cwd = ctx.build_dir, log = ctx.log })
        else
            ctx.exec(util.concat({ "ar", "rcs", util.join(libdir, "libDetourTileCache.a") }, objs),
                     { cwd = ctx.build_dir, log = ctx.log })
        end
        ctx.exec({ "cp", "-a", modInc .. "/.", incdir .. "/" }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "DetourTileCache" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
