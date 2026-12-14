-- imgui-core 1.91.8 -- atomic core library of Dear ImGui (no platform/renderer backend).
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
        local incdir = util.join(ctx.prefix, "include", "imgui")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir); fs.mkdirs(libdir)
        local bt = ctx.build_type and ctx.build_type() or "Release"
        local optFlag = (bt == "Debug") and "-O0" or ((bt == "MinSizeRel") and "-Os" or "-O2")
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local std = ctx.option and ctx.option("cxx_standard", "c++17") or "c++17"
        local sources = { "imgui.cpp", "imgui_draw.cpp", "imgui_tables.cpp", "imgui_widgets.cpp" }
        if ctx.option and ctx.option("demo", true) ~= false then
            sources[#sources + 1] = "imgui_demo.cpp"
        end
        local extraArgs = ctx.all_args and ctx.all_args() or {}
        local objs = {}
        for _, src in ipairs(sources) do
            local obj = util.join(ctx.build_dir, (src:gsub("%.cpp$", ".o")))
            local cmd = { ctx.compiler.wrapper_cxx, "-c", optFlag, "-fPIC", "-std=" .. tostring(std), "-I", ctx.src }
            if bt == "Debug" or bt == "RelWithDebInfo" then cmd[#cmd + 1] = "-g" end
            for _, a in ipairs(extraArgs) do cmd[#cmd + 1] = a end
            cmd[#cmd + 1] = util.join(ctx.src, src)
            cmd[#cmd + 1] = "-o"; cmd[#cmd + 1] = obj
            ctx.record({ directory = ctx.src, file = util.join(ctx.src, src), arguments = cmd, output = obj, tag = ctx.key })
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
            objs[#objs + 1] = obj
        end
        if linkage == "shared" then
            ctx.exec(util.concat({ ctx.compiler.wrapper_cxx, "-shared", "-o", util.join(libdir, "libimgui.so") }, objs),
                     { cwd = ctx.build_dir, log = ctx.log })
        else
            ctx.exec(util.concat({ "ar", "rcs", util.join(libdir, "libimgui.a") }, objs),
                     { cwd = ctx.build_dir, log = ctx.log })
        end
        ctx.exec({ "sh", "-c", "cp -f *.h '" .. incdir .. "/'" }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = { incdir, util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "imgui" },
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
