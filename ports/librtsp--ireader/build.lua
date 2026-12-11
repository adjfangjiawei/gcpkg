-- librtsp 1.0.0 -- atomic RTSP/SDP client and server library (ireader/media-server).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "librtsp--ireader",
    version = "1.0.0",
    description = "librtsp RTSP/SDP client and server (ireader/media-server)",
    license = "MIT",
    homepage = "https://github.com/ireader/media-server",
    source = {
        url = "https://codeload.github.com/ireader/media-server/tar.gz/refs/tags/v1.0.0",
        sha256 = "91c099160dc6e94ea1c4532058f1bedcec5058cb072de00264a2596e9c1c403e",
        strip = 1,
    },
    dependencies = { "ireader-sdk--ireader" },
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
