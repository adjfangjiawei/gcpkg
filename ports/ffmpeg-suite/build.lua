-- ffmpeg-suite 7.1.1 -- umbrella meta-port composing all 7 atomic FFmpeg libraries.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "ffmpeg-suite",
    version = "7.1.1",
    license = "LGPL-2.1-or-later",
    homepage = "https://ffmpeg.org",
    description = "Modular FFmpeg umbrella composing atomic ffmpeg-avutil, swresample, swscale, avcodec, avformat, avfilter, and avdevice",
    dependencies = { "ffmpeg-avutil" },
}
