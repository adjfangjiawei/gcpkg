-- libvpx 1.15.0 -- gcpkg port definition.
-- VP8/VP9 codec: SIMD configure using the nasm tool port on PATH.

local fs = require("gcpkg.fs")

return {
    name = "libvpx--webmproject",
    version = "1.15.0",
    license = "BSD-3-Clause",
    homepage = "https://www.webmproject.org",
    description = "VP8/VP9 video codec (SIMD via the nasm tool port)",
    source = {
        url = "https://codeload.github.com/webmproject/libvpx/tar.gz/refs/tags/v1.15.0",
        sha256 = "e935eded7d81631a538bfae703fd1e293aad1c7fd3407ba00440c95105d2011e",
        strip = 1,
    },
    dependencies = {
        "nasm",
      },
    build = function(ctx)
        local util = require("gcpkg.util")
        local optionsMod = require("gcpkg.options")
        local opt = ctx.options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local bt = ctx.build_type and ctx.build_type() or nil
        local j = tostring(ctx.jobs or 4)
        local baseFlags = {
            "--prefix=" .. ctx.prefix,
            "--target=" .. tostring(ctx.option("target", "x86_64-linux-gcc")),
            "--as=" .. tostring(ctx.option("as", "nasm")),
            "--enable-pic",
        }
        if linkage == "shared" then
            baseFlags[#baseFlags + 1] = "--enable-shared"
            baseFlags[#baseFlags + 1] = "--disable-static"
        elseif linkage == "both" then
            baseFlags[#baseFlags + 1] = "--enable-shared"
            baseFlags[#baseFlags + 1] = "--enable-static"
        else
            baseFlags[#baseFlags + 1] = "--enable-static"
            baseFlags[#baseFlags + 1] = "--disable-shared"
        end
        if bt and tostring(bt):lower() == "debug" then
            baseFlags[#baseFlags + 1] = "--enable-debug"
        end
        local cfg = util.concat({ "./configure" }, optionsMod.dedup_configure_args(ctx.all_args(baseFlags)))
        ctx.exec(cfg, { cwd = ctx.src, log = ctx.log })
        local vars = util.merge((ctx.manifest_options or {}).vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}), { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars), { cwd = ctx.src, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs  = { ctx.prefix .. "/lib" },
            libs     = { "vpx" },
            binaries = {},
        }
    end,

}
