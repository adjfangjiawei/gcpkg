-- live555 2021.11.14 -- gcpkg port definition.
-- Upstream has no install target: ./genMakefiles linux, make, then copy the per-component .a and headers into the gcpkg prefix.



return {
    name = "live555",
    version = "2021.11.14",
    description = "live555 RTSP/RTP streaming libraries",
    license = "LGPL-2.1",
    homepage = "http://www.live555.com",
    source = {
        url = "https://download.videolan.org/pub/contrib/live555/live555_2021.11.14.orig.tar.gz",
        sha256 = "d529de55077edddf23d3bfd6878c17c0b0d6e515aba84be4276fdec51d4fc898",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local opt = ctx.options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local cfgOpt = tostring(ctx.option("config", ""))
        local config = (cfgOpt ~= "" and cfgOpt) or (linkage == "shared" and "linux-with-shared-libraries" or "linux")
        ctx.exec({ "./genMakefiles", config }, { cwd = ctx.src, log = ctx.log })
        local vars = util.merge({
            C_COMPILER = ctx.compiler.wrapper_cc,
            CPLUSPLUS_COMPILER = ctx.compiler.wrapper_cxx,
        }, (ctx.manifest_options or {}).vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        -- live555 makefiles are not parallel-safe; serial by default unless overridden.
        ctx.exec(util.concat({ "make", "-j" .. tostring(opt.jobs or 1) }, makeVars, opt.targets or {}),
                 { cwd = ctx.src, log = ctx.log })
        local cp = "mkdir -p '" .. ctx.prefix .. "/lib' '" .. ctx.prefix .. "/include' && " ..
                   "cp -af */lib*.a */lib*.so* '" .. ctx.prefix .. "/lib/' 2>/dev/null || true; " ..
                   "cp -f */include/* '" .. ctx.prefix .. "/include/' 2>/dev/null || true"
        ctx.exec({ "sh", "-c", cp }, { cwd = ctx.src, log = ctx.log })
        local res = {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = { "liveMedia", "groupsock", "BasicUsageEnvironment", "UsageEnvironment" },
            binaries = {},
        }
        if linkage == "shared" then
            res.link_flags = { "-Wl,-rpath," .. ctx.prefix .. "/lib" }
        end
        return res
    end,
}
