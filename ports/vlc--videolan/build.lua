-- vlc--videolan 3.0.24 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "vlc--videolan",
    version = "3.0.24",
    license = "GPL-2.0-or-later",
    homepage = "https://www.videolan.org/vlc/",
    description = "VLC cross-platform multimedia player and libvlc framework",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/videolan/vlc/tar.gz/refs/tags/3.0.24",
        strip = 1,
    },
    dependencies = { "zlib--madler", "ffmpeg" },
    pre_configure = function(ctx)
        local fs = require("gcpkg.fs")
        if not fs.isfile(ctx.src .. "/configure") then
            if fs.isfile(ctx.src .. "/autogen.sh") then
                ctx.exec({ "sh", "autogen.sh" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            else
                ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            end
        end
    end,
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-lua", "--disable-qt" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "vlc", "vlccore" },
        binaries = { "@PREFIX@/bin" },
    },
}
