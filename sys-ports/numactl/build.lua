-- numactl 2.0.19 -- atomic NUMA CLI tools (numactl, numastat, numademo, memhog, migratepages, migspeed).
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
        local dep = assert(ctx.dep("system-lib/numactl/libnuma"), "gcpkg: numactl requires libnuma")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local inc = util.join(dep.prefix, "include")
        local libdir = util.join(dep.prefix, "lib")
        local ver = '-DVERSION="2.0.19"'
        local tools = {
            { "numactl",      { "numactl.c", "util.c", "shm.c" }, { ver }, { "-lnuma" } },
            { "numastat",     { "numastat.c" }, { "-std=gnu99", ver }, {} },
            { "numademo",     { "numademo.c", "stream_lib.c", "mt.c", "clearcache.c", "util.c" }, { "-DHAVE_STREAM_LIB", "-DHAVE_MT", "-DHAVE_CLEAR_CACHE" }, { "-lnuma", "-lm" } },
            { "migratepages", { "migratepages.c", "util.c" }, {}, { "-lnuma" } },
            { "migspeed",     { "migspeed.c", "util.c" }, {}, { "-lnuma" } },
            { "memhog",       { "memhog.c", "util.c" }, {}, { "-lnuma" } },
        }
        for _, t in ipairs(tools) do
            local cmd = { cc, "-O2", "-I" .. inc, "-I" .. ctx.src }
            for _, fl in ipairs(t[3]) do cmd[#cmd + 1] = fl end
            for _, s in ipairs(t[2]) do cmd[#cmd + 1] = util.join(ctx.src, s) end
            cmd[#cmd + 1] = "-L" .. libdir
            cmd[#cmd + 1] = "-Wl,-rpath," .. libdir
            for _, l in ipairs(t[4]) do cmd[#cmd + 1] = l end
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = util.join(bindir, t[1])
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
