-- liblmdb 0.9.31 -- atomic LMDB transactional key/value C library ONLY.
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
        local d = util.join(ctx.src, "libraries", "liblmdb")
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local link = ctx.linkage and ctx.linkage() or "static"
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        fs.copy(util.join(d, "lmdb.h"), util.join(incdir, "lmdb.h"))
        local objs = {}
        for _, f in ipairs({ "mdb.c", "midl.c" }) do
            local o = util.join(d, "_" .. f .. ".o")
            ctx.exec({ cc, "-O2", "-fPIC", "-pthread", "-W", "-Wall", "-Wno-unused-parameter", "-c", util.join(d, f), "-o", o }, { cwd = d, log = ctx.log })
            objs[#objs + 1] = o
        end
        if link == "shared" then
            ctx.exec({ cc, "-shared", "-Wl,-soname,liblmdb.so", objs[1], objs[2], "-pthread", "-o", util.join(libdir, "liblmdb.so") }, { cwd = d, log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "liblmdb.a"), objs[1], objs[2] }, { cwd = d, log = ctx.log })
        end
        local res = {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "lmdb", "pthread" },
            binaries = {},
        }
        if link == "shared" then
            res.link_flags = { "-Wl,-rpath," .. libdir }
        end
        return res
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
