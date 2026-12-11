-- recast-debugutils 1.6.0 -- atomic compiled component of RecastNavigation.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return {
    name = "recast-debugutils--recastnavigation",
    version = "1.6.0",
    license = "Zlib",
    homepage = "https://recastnav.com",
    description = "DebugUtils visualization helpers for Recast & Detour (atomic component)",
    source = {
        url = "https://codeload.github.com/recastnavigation/recastnavigation/tar.gz/refs/tags/v1.6.0",
        strip = 1,
    },
    dependencies = { "recast--recastnavigation", "detour--recastnavigation", "detour-tilecache--recastnavigation" },
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir); fs.mkdirs(libdir)
        local modInc = util.join(ctx.src, "DebugUtils", "Include")
        local modSrc = util.join(ctx.src, "DebugUtils", "Source")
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
            ctx.exec(util.concat({ ctx.compiler.wrapper_cxx, "-shared", "-o", util.join(libdir, "libDebugUtils.so") }, objs),
                     { cwd = ctx.build_dir, log = ctx.log })
        else
            ctx.exec(util.concat({ "ar", "rcs", util.join(libdir, "libDebugUtils.a") }, objs),
                     { cwd = ctx.build_dir, log = ctx.log })
        end
        ctx.exec({ "cp", "-a", modInc .. "/.", incdir .. "/" }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "DebugUtils" },
            binaries = {},
        }
    end,
}
