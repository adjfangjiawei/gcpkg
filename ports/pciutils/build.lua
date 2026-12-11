-- pciutils 3.15.0 -- gcpkg port definition.
-- PCI enumeration (lspci) + libpci; hand-written Makefile, install target writes /sbin so build.lua collects artifacts into the prefix.


return {
    name = "pciutils",
    version = "3.15.0",
    license = "GPL-2.0",
    homepage = "https://mj.ucw.cz/sw/pciutils/",
    description = "PCI device enumeration (lspci) and libpci",
    source = {
        url = "https://codeload.github.com/pciutils/pciutils/tar.gz/refs/tags/v3.15.0",
        sha256 = "06f467642057599acf396bc17340452fac3308f1e08be19e0c32587e42d7017b",
        strip = 1,
    },
    dependencies = {
        "zlib--madler",
      },
    build = function(ctx)
        local util = require("gcpkg.util")
        local j = tostring(ctx.jobs or 4)
        local work = ctx.src
        local p = ctx.prefix
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        -- Many kernel-tool Makefiles hardcode CC=gcc; a command-line override
        -- keeps the gcpkg-intercept wrapper in place so compdb is produced.
        local cmd = { "make", "-j" .. j, "CC=" .. ctx.env.CC, "PREFIX=" .. p }
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local link = ctx.linkage and ctx.linkage() or nil
        if link == "shared" and vars.SHARED == nil then
            vars.SHARED = "yes"
        elseif link == "static" and vars.SHARED == nil then
            vars.SHARED = "no"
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
        local cp = "mkdir -p '" .. p .. "/lib' '" .. p .. "/include/pci' '" .. p .. "/sbin' && " ..
                   "cp -af *.a *.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -af lib/*.a lib/*.so* '" .. p .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f *.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f lib/*.h '" .. p .. "/include/pci/' 2>/dev/null || true; " ..
                   "cp -f lib/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f include/*.h '" .. p .. "/include/' 2>/dev/null || true; " ..
                   "cp -f lspci setpci update-pciids '" .. p .. "/sbin/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = work, log = ctx.log })
        return {
            includes = { p .. "/include" },
            libdirs = { p .. "/lib" },
            libs = {
            "pci",
          },
            binaries = { p .. "/sbin" },
        }
    end,
}
