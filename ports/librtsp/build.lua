-- librtsp 1.0.0 -- gcpkg port definition.
-- ireader/media-server is a multi-library repo; the build hook enters librtsp/. Adjust its gcc script per upstream README if the layout changes.



return {
    name = "librtsp",
    version = "1.0.0",
    description = "librtsp RTSP/SDP client and server (ireader/media-server)",
    license = "MIT",
    homepage = "https://github.com/ireader/media-server",
    source = {
        url = "https://codeload.github.com/ireader/media-server/tar.gz/refs/tags/v1.0.0",
        sha256 = "91c099160dc6e94ea1c4532058f1bedcec5058cb072de00264a2596e9c1c403e",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local d = util.join(ctx.src, "librtsp")
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local bt = ctx.build_type and ctx.build_type() or nil
        if bt == "Debug" and vars.RELEASE == nil then
            vars.RELEASE = "0"
        elseif (bt == "Release" or bt == "RelWithDebInfo") and vars.RELEASE == nil then
            vars.RELEASE = "1"
        end
        local cmd = { "make", "-j1", "CC=" .. ctx.env.CC }
        for _, k in ipairs(util.keys(vars)) do
            cmd[#cmd + 1] = k .. "=" .. tostring(vars[k])
        end
        for _, a in ipairs(ctx.all_args and ctx.all_args() or {}) do
            cmd[#cmd + 1] = a
        end
        for _, t in ipairs(opts.targets or {}) do cmd[#cmd + 1] = tostring(t) end
        ctx.exec(cmd, { cwd = d, log = ctx.log })
        local cp = "mkdir -p '" .. ctx.prefix .. "/lib' '" .. ctx.prefix .. "/include' && " ..
                   "cp -af *.a *.so* '" .. ctx.prefix .. "/lib/' 2>/dev/null || true; " ..
                   "cp -af debug*/*.a release*/*.a '" .. ctx.prefix .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f include/*.h '" .. ctx.prefix .. "/include/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = d, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = { "rtsp" },
            binaries = {},
        }
    end,
}
