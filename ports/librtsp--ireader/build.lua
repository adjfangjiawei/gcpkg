-- librtsp 1.0.0 -- atomic RTSP/SDP client and server library (ireader/media-server).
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
        local sdk = assert(ctx.dep("ireader-sdk"), "gcpkg: librtsp requires ireader-sdk")
        local d = util.join(ctx.src, "librtsp")
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local incs = {
            "-I" .. d,
            "-I" .. util.join(d, "include"),
            "-I" .. util.join(sdk.prefix, "include"),
            "-I" .. util.join(ctx.src, "librtp", "include"),
            "-I" .. util.join(ctx.src, "libmpeg", "include"),
            "-I" .. util.join(ctx.src, "libflv", "include"),
            "-I" .. util.join(ctx.src, "libmov", "include"),
            "-I" .. util.join(ctx.src, "libmkv", "include"),
        }
        local dirs = { "source", "source/client", "source/server", "source/utils", "source/sdp" }
        local objs = {}
        local idx = 0
        for _, sub in ipairs(dirs) do
            local full = util.join(d, sub)
            for _, f in ipairs(fs.listdir(full) or {}) do
                if f:match("%.c$") and f ~= "rtsp-demuxer.c" and f ~= "rtsp-muxer.c" then
                    idx = idx + 1
                    local o = util.join(d, "_rtsp_" .. tostring(idx) .. ".o")
                    local cmd = { cc, "-O2", "-fPIC", "-DOS_LINUX", "-DRTP_OVER_RTSP_TRY_TO_FIND_NEXT_PACKET" }
                    for _, inc in ipairs(incs) do cmd[#cmd + 1] = inc end
                    cmd[#cmd + 1] = "-c"
                    cmd[#cmd + 1] = util.join(full, f)
                    cmd[#cmd + 1] = "-o"
                    cmd[#cmd + 1] = o
                    ctx.exec(cmd, { cwd = d, log = ctx.log })
                    objs[#objs + 1] = o
                end
            end
        end
        local arcmd = { ar, "rcs", util.join(libdir, "librtsp.a") }
        for _, o in ipairs(objs) do arcmd[#arcmd + 1] = o end
        ctx.exec(arcmd, { cwd = d, log = ctx.log })
        ctx.exec({ "cp", "-af", util.join(d, "include") .. "/.", incdir .. "/" }, { log = ctx.log })
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "rtsp" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
