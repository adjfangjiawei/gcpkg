-- numactl 2.0.19 -- atomic NUMA CLI tools (numactl, numastat, numademo, memhog, migratepages, migspeed).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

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
