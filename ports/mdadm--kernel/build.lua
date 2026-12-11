-- mdadm 4.4 -- gcpkg port definition.
-- MD RAID query/management; hand-written Makefile.


return {
    name = "mdadm--kernel",
    version = "4.4",
    license = "GPL-2.0",
    homepage = "https://git.kernel.org/pub/scm/utils/mdadm/mdadm.git",
    description = "MD RAID management/query tools",
    source = {
        url = "https://git.kernel.org/pub/scm/utils/mdadm/mdadm.git/snapshot/mdadm-4.4.tar.gz",
        sha256 = "680fed532857088e0cd87c56c00033ae35eae0a3f9cb7e1523b345ba8717fb93",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local j = tostring(ctx.jobs or 4)
        local work = ctx.src
        local p = ctx.prefix
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        -- Many kernel-tool Makefiles hardcode CC=gcc; a command-line override
        -- keeps the gcpkg-intercept wrapper in place so compdb is produced.
        local cmd = { "make", "-j" .. j, "CC=" .. ctx.env.CC }
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        for _, k in ipairs(util.keys(vars)) do
            cmd[#cmd + 1] = k .. "=" .. tostring(vars[k])
        end
        for _, a in ipairs(ctx.all_args and ctx.all_args() or {}) do
            cmd[#cmd + 1] = a
        end
        for _, t in ipairs(opts.targets or {}) do
            cmd[#cmd + 1] = tostring(t)
        end
        ctx.exec(cmd, { cwd = work, log = ctx.log })
        -- Hand-written kernel-tool Makefiles install into /sbin or /usr, which
        -- a non-root build cannot do. Collect the built archives, headers and
        -- binaries into the gcpkg prefix instead (upstream is not patched).
        local cp = "mkdir -p '" .. p .. "/lib' '" .. p .. "/include' '" .. p .. "/sbin' && " ..
                   "cp -f *.a '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f lib/*.a '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f *.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f lib/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f include/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f mdadm mdmon '" .. p .. "/sbin/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = work, log = ctx.log })
        return {
            includes = { p .. "/include" },
            libdirs = { p .. "/lib" },
            libs = {},
            binaries = { p .. "/sbin" },
        }
    end,
}
