-- attr-cli 2.5.2 -- atomic extended attribute CLI tools (attr, getfattr, setfattr).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local fs = ctx.fs
        local _spec = (function()
return {
    build = function(ctx)
        local dep = assert(ctx.dep("libattr"), "gcpkg: attr-cli requires libattr")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        local cfgdir = util.join(ctx.src, "_gcpkg_cfg")
        fs.mkdirs(bindir)
        fs.mkdirs(cfgdir)
        fs.write(util.join(cfgdir, "config.h"), [[
#define VERSION "2.5.2"
#define PACKAGE "attr"
#define LOCALEDIR "/usr/share/locale"
#define HAVE_ALLOCA_H 1
#define HAVE_ATTR_ATTRIBUTES_H 1
#define HAVE_SYS_XATTR_H 1
]])
        local libdir = util.join(dep.prefix, "lib")
        local misc = {
            util.join(ctx.src, "libmisc", "high_water_alloc.c"),
            util.join(ctx.src, "libmisc", "next_line.c"),
            util.join(ctx.src, "libmisc", "quote.c"),
            util.join(ctx.src, "libmisc", "unquote.c"),
            util.join(ctx.src, "libmisc", "walk_tree.c"),
        }
        for _, tool in ipairs({ "attr", "getfattr", "setfattr" }) do
            local cmd = {
                cc, "-O2", "-DHAVE_CONFIG_H", "-D_GNU_SOURCE",
                "-I" .. cfgdir,
                "-I" .. util.join(ctx.src, "include"),
                "-I" .. util.join(dep.prefix, "include"),
                util.join(ctx.src, "tools", tool .. ".c"),
            }
            for _, m in ipairs(misc) do cmd[#cmd + 1] = m end
            cmd[#cmd + 1] = "-L" .. libdir
            cmd[#cmd + 1] = "-Wl,-rpath," .. libdir
            cmd[#cmd + 1] = "-lattr"
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = util.join(bindir, tool)
            ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
