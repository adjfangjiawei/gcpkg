-- libbpf 1.8.0 -- gcpkg port definition.
-- Kernel tools/lib/bpf Makefile: build in src/ then install with PREFIX=<prefix>; depends on elfutils.


return {
    name = "libbpf",
    version = "1.8.0",
    license = "LGPL-2.1/BSD-2-Clause",
    homepage = "https://libbpf.readthedocs.io",
    description = "eBPF CO-RE loader library from the kernel tree",
    source = {
        url = "https://codeload.github.com/libbpf/libbpf/tar.gz/refs/tags/v1.8.0",
        sha256 = "b7a1e685f90f6a63ead0dd85d053694b222975da8d09c1a966041cff6f0055ff",
        strip = 1,
    },
    dependencies = {
        "elfutils--sourceware",
        "zlib--madler",
      },
    build = function(ctx)
        local util = require("gcpkg.util")
        local d = util.join(ctx.src, "src")
        local j = tostring(ctx.jobs or 4)
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local link = ctx.linkage and ctx.linkage() or nil
        if link == "static" and vars.BUILD_STATIC_ONLY == nil then
            vars.BUILD_STATIC_ONLY = "y"
        elseif link == "shared" and vars.BUILD_STATIC_ONLY == nil then
            vars.BUILD_STATIC_ONLY = "n"
        end
        local extra = ctx.all_args and ctx.all_args() or {}
        local bcmd = { "make", "-j" .. j }
        local icmd = { "make", opts.install_target or "install",
                       "PREFIX=" .. ctx.prefix,
                       "LIBDIR=" .. util.join(ctx.prefix, "lib") }
        for _, k in ipairs(util.keys(vars)) do
            local kv = k .. "=" .. tostring(vars[k])
            bcmd[#bcmd + 1] = kv
            icmd[#icmd + 1] = kv
        end
        for _, a in ipairs(extra) do
            bcmd[#bcmd + 1] = a
            icmd[#icmd + 1] = a
        end
        for _, t in ipairs(opts.targets or {}) do bcmd[#bcmd + 1] = tostring(t) end
        ctx.exec(bcmd, { cwd = d, log = ctx.log })
        ctx.exec(icmd, { cwd = d, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = { "bpf" },
            binaries = {},
        }
    end,

}
