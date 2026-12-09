-- keyutils 1.6.3 -- gcpkg port definition.
-- Linux kernel keyring; hand-written Makefile.


return {
    name = "keyutils",
    version = "1.6.3",
    license = "GPL-2.0/LGPL-2.1",
    homepage = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git",
    description = "Linux kernel keyring library and tools",
    source = {
        url = "https://git.kernel.org/pub/scm/linux/kernel/git/dhowells/keyutils.git/snapshot/keyutils-1.6.3.tar.gz",
        sha256 = "a61d5706136ae4c05bd48f86186bcfdbd88dd8bd5107e3e195c924cfc1b39bb4",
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
        local link = ctx.linkage and ctx.linkage() or nil
        if link == "static" then
            if vars.NO_SOLIB == nil then vars.NO_SOLIB = "1" end
            if vars.NO_ARLIB == nil then vars.NO_ARLIB = "0" end
        elseif link == "shared" then
            if vars.NO_SOLIB == nil then vars.NO_SOLIB = "0" end
        end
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
                   "cp -af *.a *.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -af lib/*.a lib/*.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f *.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f lib/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f include/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f keyctl request-key '" .. p .. "/sbin/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = work, log = ctx.log })
        return {
            includes = { p .. "/include" },
            libdirs = { p .. "/lib" },
            libs = {
            "keyutils",
          },
            binaries = { p .. "/sbin" },
        }
    end,
}
