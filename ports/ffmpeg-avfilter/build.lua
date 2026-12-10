-- ffmpeg-avfilter 7.1.1 -- atomic FFmpeg libavfilter component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local optionsMod = require("gcpkg.options")

return recipe.make {
    name = "ffmpeg-avfilter",
    version = "7.1.1",
    license = "LGPL-2.1-or-later",
    homepage = "https://ffmpeg.org",
    description = "FFmpeg atomic libavfilter audio/video filter graph library",
    source = {
        url = "https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz",
        strip = 1,
    },
    dependencies = { "ffmpeg-avutil", "ffmpeg-swscale", "ffmpeg-swresample", "ffmpeg-avcodec", "ffmpeg-avformat" },
    pre_build = function(ctx)
        local baseFlags = {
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
        -- this prefix owns ONLY libavfilter with zero file or symbol duplication.
        for _, other in ipairs({ "avutil", "swresample", "swscale", "avcodec", "avformat", "avdevice" }) do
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
        libs = { "avfilter" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}
