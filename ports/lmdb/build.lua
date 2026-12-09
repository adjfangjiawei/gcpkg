-- lmdb 0.9.31 -- gcpkg port definition.
-- LMDB: Makefile lives in libraries/liblmdb; custom build(ctx) uses that cwd.

local fs = require("gcpkg.fs")

return {
    name = "lmdb",
    version = "0.9.31",
    license = "OLDAP-2.8",
    homepage = "https://github.com/LMDB/lmdb",
    description = "Memory-mapped transactional key/value store",
    source = {
        url = "https://codeload.github.com/LMDB/lmdb/tar.gz/refs/tags/LMDB_0.9.31",
        sha256 = "dd70a8c67807b3b8532b3e987b0a4e998962ecc28643e1af5ec77696b081c9b0",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local d = util.join(ctx.src, "libraries", "liblmdb")
        local j = tostring(ctx.jobs or 4)
        local cc = "CC=" .. ctx.env.CC
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local bt = ctx.build_type and ctx.build_type() or nil
        if bt == "Debug" and vars.OPT == nil then
            vars.OPT = "-O0 -g"
        elseif bt == "RelWithDebInfo" and vars.OPT == nil then
            vars.OPT = "-O2 -g"
        elseif bt == "MinSizeRel" and vars.OPT == nil then
            vars.OPT = "-Os"
        end
        local extra = ctx.all_args and ctx.all_args() or {}
        local bcmd = { "make", "-j" .. j, cc }
        local icmd = { "make", opts.install_target or "install", "prefix=" .. ctx.prefix, cc }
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
            libdirs  = { ctx.prefix .. "/lib" },
            libs     = {
            "lmdb",
          },
            binaries = { ctx.prefix .. "/bin" },
        }
    end,

}
