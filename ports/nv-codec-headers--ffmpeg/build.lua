-- nv-codec-headers--ffmpeg 12.2.72.0 -- gcpkg header-only port for FFmpeg NVDEC/NVENC.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return {
    build = function(ctx)
        ctx.exec({
            "make", "install",
            "PREFIX=" .. ctx.prefix,
            "LIBDIR=lib",
        }, { cwd = ctx.src, log = ctx.log })
        local pc = util.join(ctx.prefix, "lib", "pkgconfig", "ffnvcodec.pc")
        assert(fs.isfile(pc), "nv-codec-headers--ffmpeg: missing installed ffnvcodec.pc at " .. pc)
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = {},
            binaries = {},
        }
    end,
}
