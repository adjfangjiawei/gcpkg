-- Atomic Linux capabilities CLI tools (`capsh`, `getcap`, `getpcaps`, `setcap`) (Redline 6).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.mode ~= "source" then return nil end
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end,
    build = function(ctx)
        local fs = ctx.fs
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local ver = tostring(ctx.version or "2.76")
        atomic.check_version_range(ctx.name, ver, "2.0.0", "7.99.99")

        local capDep = assert(ctx.dep("sys-ports/libcap--kernel/libcap"),
            "libcap/cli: missing sys-ports/libcap--kernel/libcap")
        local hdrDep = assert(ctx.dep("sys-ports/libcap--kernel/headers"),
            "libcap/cli: missing sys-ports/libcap--kernel/headers")
        local capLib = assert(atomic.find_dep_lib(capDep, { "cap" }),
            "libcap/cli: missing libcap library")

        local srcDir = recipe.acquire_source(ctx)
        local progs = util.join(srcDir, "progs")
        local hdrInc = util.join(hdrDep.prefix, "include")
        local privDir = util.join(hdrDep.prefix, "share", "libcap-internal")
        local incDirs = { hdrInc, util.join(hdrInc, "uapi"), privDir, progs }

        local binDir = util.join(ctx.prefix, "bin")
        local binMap = {}
        for _, prog in ipairs({ "getpcaps", "getcap", "setcap" }) do
            local src = util.join(progs, prog .. ".c")
            assert(fs.isfile(src), "libcap/cli: missing progs/" .. prog .. ".c")
            atomic.build_atomic_exe(ctx, {
                exe_name = prog,
                version = ver,
                languages = "C",
                sources = { src },
                include_dirs = incDirs,
                defines = { "_LARGEFILE64_SOURCE", "_FILE_OFFSET_BITS=64" },
                cflags = { "-std=gnu11" },
                link_libs = { capLib },
                dep_keys = capDep.key and { capDep.key } or {},
            })
            binMap[prog] = util.join(binDir, prog)
        end

        atomic.build_atomic_exe(ctx, {
            exe_name = "capsh",
            version = ver,
            languages = "C",
            sources = { util.join(progs, "capsh.c"), util.join(progs, "capshdoc.c") },
            include_dirs = incDirs,
            defines = { "_LARGEFILE64_SOURCE", "_FILE_OFFSET_BITS=64", 'SHELL="/bin/sh"' },
            cflags = { "-std=gnu11" },
            link_libs = { capLib },
            dep_keys = capDep.key and { capDep.key } or {},
        })
        binMap.capsh = util.join(binDir, "capsh")

        return {
            binaries = { binDir },
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end,
}
