-- uthash 2.3.0 -- gcpkg port definition.
-- Header-only C containers; one real upstream test TU is compiled for compdb.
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
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local headers = util.join(ctx.src, "src")
        local compileTests = ctx.option and ctx.option("compile_tests", true)
        if compileTests ~= false then
            local bt = ctx.build_type and ctx.build_type() or "Release"
            local optFlag = (bt == "Debug") and "-O0" or ((bt == "MinSizeRel") and "-Os" or "-O2")
            local extraArgs = ctx.all_args and ctx.all_args() or {}
            local function compile(src, args, cxx)
                local obj = util.join(ctx.build_dir, util.basename(src):gsub("%.", "_") .. ".o")
                local cmd = { cxx and ctx.compiler.wrapper_cxx or ctx.compiler.wrapper_cc,
                              "-c", optFlag }
                if bt == "Debug" or bt == "RelWithDebInfo" then cmd[#cmd + 1] = "-g" end
                for _, a in ipairs(args) do cmd[#cmd + 1] = a end
                for _, a in ipairs(extraArgs) do cmd[#cmd + 1] = a end
                cmd[#cmd + 1] = util.join(ctx.src, src)
                cmd[#cmd + 1] = "-o"
                cmd[#cmd + 1] = obj
                ctx.record({ directory = ctx.src, file = util.join(ctx.src, src),
                             arguments = cmd, output = obj, tag = ctx.key })
                ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
                return obj
            end
            compile("tests/test1.c", { "-I", headers }, false)
        end
        for _, name in ipairs(fs.listdir(headers) or {}) do
            if util.ext(name) == "h" then
                ctx.exec({ "cp", "-a", util.join(headers, name), incdir }, { log = ctx.log })
            end
        end
        return {
            includes = { incdir }, libdirs = { libdir },
            libs = {}, binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
