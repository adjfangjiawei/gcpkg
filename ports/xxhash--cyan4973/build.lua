-- xxhash 0.8.4 -- gcpkg port definition.
-- Hand-written Makefile: make && make install PREFIX=<prefix>.


return {
    name = "xxhash--cyan4973",
    version = "0.8.4",
    license = "BSD-2-Clause",
    homepage = "https://github.com/Cyan4973/xxHash",
    description = "Extremely fast non-cryptographic hash",
    source = {
        url = "https://codeload.github.com/Cyan4973/xxHash/tar.gz/refs/tags/v0.8.4",
        sha256 = "5738270935e7c3d38a79b3adf7c9692566ce7895a25f67de43ad52ab504acd32",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local j = tostring(ctx.jobs or 4)
        local vars = util.merge({ CC = ctx.compiler.wrapper_cc, PREFIX = ctx.prefix }, mo.vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        local extra = ctx.all_args and ctx.all_args() or {}
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, extra, opt.targets or {}), { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars, extra), { cwd = ctx.src, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = { "xxhash" },
            binaries = { ctx.prefix .. "/bin" },
        }
    end,

}
