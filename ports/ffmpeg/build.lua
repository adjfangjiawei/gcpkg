-- ffmpeg 9.0.2 -- gcpkg port definition.
-- Full internal codec set plus source-built x264/x265/LAME/libass; no autodetected system libs.
-- License files are installed under share/doc/ffmpeg by gcpkg.r20.
local r20 = require("gcpkg.r20")
local util = require("gcpkg.util")
local optionsMod = require("gcpkg.options")

return {
    name = "ffmpeg",
    version = "9.0.2",
    license = "LGPL-2.1-or-later/GPL-2.0-or-later",
    homepage = "https://ffmpeg.org/",
    description = "FFmpeg libraries with configurable codecs and source-port dependencies",
    source = { url = "https://codeload.github.com/FFmpeg/FFmpeg/tar.gz/refs/tags/n9.0.2", sha256 = "6e374ed621e48faa40639307dff48ba6fe574a509977956d2cce9669b7cc27e9", strip = 1 },
    dependencies = { "x264", "x265", "lame", "libass", "zlib" },
    build = function(ctx)
        r20.restrict_pkgconfig(ctx)
        local cflags, ldflags = r20.flags(ctx)
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local bt = ctx.build_type and ctx.build_type() or nil
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local baseFlags = {
            "--cc=" .. ctx.compiler.wrapper_cc,
            "--cxx=" .. ctx.compiler.wrapper_cxx,
            "--pkg-config=" .. ctx.env.PKG_CONFIG,
            "--prefix=" .. ctx.prefix,
            "--libdir=" .. util.join(ctx.prefix, "lib"),
            "--incdir=" .. util.join(ctx.prefix, "include"),
            "--pkgconfigdir=" .. util.join(ctx.prefix, "lib", "pkgconfig"),
            "--pkg-config-flags=--static",
            "--extra-cflags=" .. cflags,
            "--extra-ldflags=" .. ldflags,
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
            baseFlags[#baseFlags + 1] = "--enable-debug=3"
            baseFlags[#baseFlags + 1] = "--disable-optimizations"
            baseFlags[#baseFlags + 1] = "--disable-stripping"
        end
        local depSwitches = {
            { "x264", "--enable-libx264", "-lx264" },
            { "x265", "--enable-libx265", "-lx265" },
            { "lame", "--enable-libmp3lame", "-lmp3lame" },
            { "libass", "--enable-libass", "-lass" },
            { "zlib", "--enable-zlib", "-lz" },
        }
        local linkFlags = {}
        for _, item in ipairs(depSwitches) do
            if ctx.dep(item[1]) and ctx.option(item[1], true) ~= false then
                baseFlags[#baseFlags + 1] = item[2]
                linkFlags[#linkFlags + 1] = item[3]
            end
        end
        for _, lf in ipairs({ "-lpthread", "-lm", "-ldl", "-lstdc++" }) do
            linkFlags[#linkFlags + 1] = lf
        end
        local filtered = optionsMod.dedup_configure_args(ctx.all_args(baseFlags))
        local cfg = util.concat({ util.join(ctx.src, "configure") }, filtered)
        -- Fast scoped configure without reuse across builds.
        ctx.exec(cfg, { cwd = ctx.src, log = ctx.log })
        local j = tostring(ctx.jobs or 4)
        local vars = util.merge({
            CC = ctx.compiler.wrapper_cc,
            CXX = ctx.compiler.wrapper_cxx,
        }, mo.vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do
            makeVars[#makeVars + 1] = tostring(k) .. "=" .. tostring(vars[k])
        end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}),
                 { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars),
                 { cwd = ctx.src, log = ctx.log })
        if opt.skip_post_install ~= true then
            r20.license(ctx, { "LICENSE.md", "COPYING.GPLv2", "COPYING.GPLv3",
                               "COPYING.LGPLv2.1", "COPYING.LGPLv3" })
        end
        local bins = {}
        if require("gcpkg.fs").isdir(util.join(ctx.prefix, "bin")) then
            bins[#bins + 1] = util.join(ctx.prefix, "bin")
        end
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "avcodec", "avformat", "avutil", "swscale", "swresample" },
            binaries = bins,
            link_flags = linkFlags,
            compdb_files = {},
        }
    end,
}
