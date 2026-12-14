-- keyutils-cli 1.6.3 -- atomic Linux kernel keyring CLI utilities (keyctl, request-key) linked against libkeyutils.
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
        local lib = assert(ctx.dep("system-lib/keyutils--kernel/lib"), "gcpkg: keyutils-cli requires libkeyutils")
        local inc = util.join(lib.prefix, "include")
        local libdir = util.join(lib.prefix, "lib")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        ctx.exec({
            cc, "-O2", "-Wno-error",
            "-I" .. inc, "-I" .. ctx.src,
            '-DPKGBUILD="gcpkg"',
            '-DPKGVERSION="keyutils-1.6.3"',
            util.join(ctx.src, "keyctl.c"),
            util.join(ctx.src, "keyctl_testing.c"),
            util.join(ctx.src, "keyctl_watch.c"),
            "-L" .. libdir, "-Wl,-rpath," .. libdir, "-lkeyutils",
            "-o", util.join(bindir, "keyctl"),
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({
            cc, "-O2", "-Wno-error",
            "-I" .. inc, "-I" .. ctx.src,
            '-DPKGBUILD="gcpkg"',
            '-DPKGVERSION="keyutils-1.6.3"',
            util.join(ctx.src, "request-key.c"),
            "-L" .. libdir, "-Wl,-rpath," .. libdir, "-lkeyutils",
            "-o", util.join(bindir, "request-key"),
        }, { cwd = ctx.src, log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
