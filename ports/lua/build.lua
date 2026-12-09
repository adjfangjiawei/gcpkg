-- lua 5.4.7 -- gcpkg port definition.
-- Hand-written Makefile: 'make linux' then 'make install INSTALL_TOP=<prefix>'. CC is forced to gcpkg-intercept so compdb is produced.



return {
    name = "lua",
    version = "5.4.7",
    description = "Lua 5.4 interpreter and embeddable liblua",
    license = "MIT",
    homepage = "https://www.lua.org",
    source = {
        url = "https://www.lua.org/ftp/lua-5.4.7.tar.gz",
        sha256 = "9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local j = tostring(ctx.jobs or 4)
        local cc = ctx.env.CC
        local myCflags = (opt.pic == false) and "" or "-fPIC"
        if ctx.env.CFLAGS and ctx.env.CFLAGS ~= "" then
            myCflags = (myCflags ~= "" and (myCflags .. " ") or "") .. ctx.env.CFLAGS
        end
        local vars = util.merge({ CC = cc, MYCFLAGS = myCflags }, mo.vars or {}, opt.vars or {})
        local plat = ctx.option and ctx.option("platform", "linux") or "linux"
        local targets = opt.targets or { tostring(plat) }
        local cmd = { "make", "-j" .. j }
        for _, t in ipairs(targets) do cmd[#cmd + 1] = tostring(t) end
        for _, k in ipairs(util.keys(vars)) do cmd[#cmd + 1] = k .. "=" .. tostring(vars[k]) end
        for _, a in ipairs(ctx.all_args and ctx.all_args() or {}) do cmd[#cmd + 1] = a end
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "make", opt.install_target or "install", "INSTALL_TOP=" .. ctx.prefix, "CC=" .. cc },
                 { cwd = ctx.src, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = { "lua" },
            binaries = { ctx.prefix .. "/bin" },
        }
    end,
}
