-- libselinux 3.8 -- gcpkg port definition.
-- SELinux userspace library; build in src/.


return {
    name = "libselinux--selinuxproject",
    version = "3.8",
    license = "LGPL-2.1",
    homepage = "https://github.com/SELinuxProject/selinux",
    description = "SELinux userspace library",
    source = {
        url = "https://github.com/SELinuxProject/selinux/releases/download/3.8/libselinux-3.8.tar.gz",
        sha256 = "0c3756bca047c9270281d7c4dcdecd000b72e38a183c930661eba9690839b541",
        strip = 1,
    },
    dependencies = {
        "pcre2--pcre2project",
        "libseccomp--seccomp",
      },
    build = function(ctx)
        local util = require("gcpkg.util")
        local j = tostring(ctx.jobs or 4)
        local work = util.join(ctx.src, "src")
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
                   "cp -af *.a *.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -af lib/*.a lib/*.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f *.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f lib/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -rf ../include/* include/* '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f true '" .. p .. "/sbin/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = work, log = ctx.log })
        return {
            includes = { p .. "/include" },
            libdirs = { p .. "/lib" },
            libs = {
            "selinux",
          },
            binaries = { p .. "/sbin" },
        }
    end,
}
