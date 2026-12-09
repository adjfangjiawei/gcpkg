-- Dear ImGui 1.91.8 -- gcpkg port definition.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return {
    name = "imgui",
    version = "1.91.8",
    license = "MIT",
    homepage = "https://github.com/ocornut/imgui",
    description = "Bloat-free graphical user interface library for C++",
    source = {
        url = "https://codeload.github.com/ocornut/imgui/tar.gz/refs/tags/v1.91.8",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include", "imgui")
        local backdir = util.join(incdir, "backends")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir); fs.mkdirs(backdir); fs.mkdirs(libdir)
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
            local obj = util.join(ctx.build_dir, src:gsub("%.cpp$", ".o"))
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
            local cmd = util.concat({ ctx.compiler.wrapper_cxx, "-shared", "-o", util.join(libdir, "libimgui.so") }, objs)
            ctx.exec(cmd, { cwd = ctx.build_dir, log = ctx.log })
        else
            local cmd = util.concat({ "ar", "rcs", util.join(libdir, "libimgui.a") }, objs)
            ctx.exec(cmd, { cwd = ctx.build_dir, log = ctx.log })
        end
        ctx.exec({ "sh", "-c", "cp -f *.h '" .. incdir .. "/' && cp -f backends/*.h backends/*.cpp '" .. backdir .. "/' 2>/dev/null || true" },
                 { cwd = ctx.src, log = ctx.log })
        return {
            includes = { incdir, util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "imgui" },
            binaries = {},
        }
    end,
}
