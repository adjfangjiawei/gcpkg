-- SDL2 2.32.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "sdl2--libsdl-org",
    version = "2.32.2",
    license = "Zlib",
    homepage = "https://www.libsdl.org",
    description = "Simple DirectMedia Layer 2 cross-platform multimedia library",
    source = {
        url = "https://github.com/libsdl-org/SDL/releases/download/release-2.32.2/SDL2-2.32.2.tar.gz",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Modern X11/Xlib.h already defines XGenericEventCookie whenever GenericEvent is present.
        local h = util.join(ctx.src, "src", "video", "x11", "SDL_x11xinput2.h")
        local txt = fs.read(h)
        if txt and not txt:find("#if !defined(GenericEvent)", 1, true) then
            local patched = txt:gsub(
                "typedef struct XGenericEventCookie XGenericEventCookie;",
                "#if !defined(GenericEvent)\ntypedef struct XGenericEventCookie XGenericEventCookie;\n#endif",
                1
            )
            fs.write(h, patched)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2" },
        link_flags = { "-lm", "-ldl", "-lpthread" },
        binaries = { "@PREFIX@/bin" },
    },
}
