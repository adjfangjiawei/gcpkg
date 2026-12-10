-- ffmpeg-avutil 7.1.1 -- atomic FFmpeg libavutil component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local optionsMod = require("gcpkg.options")
local r20 = require("gcpkg.r20")

return recipe.make {
    name = "ffmpeg-avutil",
    version = "7.1.1",
    license = "LGPL-2.1-or-later",
    homepage = "https://ffmpeg.org",
    description = "FFmpeg atomic libavutil utility library (SIMD math, crypto, pixel/sample formats, frames, zero internal deps)",
    source = {
        url = "https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz",
        strip = 1,
    },
    dependencies = {  },
    pre_build = function(ctx)
        r20.restrict_pkgconfig(ctx)
        local baseFlags = {
            "--pkg-config=" .. ctx.env.PKG_CONFIG,
            "--prefix=" .. ctx.prefix,
            "--cc=" .. ctx.compiler.wrapper_cc,
            "--cxx=" .. ctx.compiler.wrapper_cxx,
            "--disable-autodetect",
            "--disable-debug",
        }
        local cfg = util.concat({ "./configure" }, optionsMod.dedup_configure_args(ctx.all_args(baseFlags)))
        ctx.exec(cfg, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    end,
    make = {
        pass_args = false,
        targets = { "all" },
        install_target = "install",
    },
    post_install = function(ctx)
        -- Prune lower-layer FFmpeg libs/headers owned by sibling atomic ports so
        -- this prefix owns ONLY libavutil with zero file or symbol duplication.
        for _, other in ipairs({ "swresample", "swscale", "avcodec", "avformat", "avfilter", "avdevice" }) do
            for _, ext in ipairs({ ".a", ".so" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ext))
            end
            fs.rm(util.join(ctx.prefix, "include", "lib" .. other))
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", "lib" .. other .. ".pc"))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "avutil" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}
