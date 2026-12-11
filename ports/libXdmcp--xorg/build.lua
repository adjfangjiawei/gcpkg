-- X Display Manager Control Protocol library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "libXdmcp--xorg",
    version = "1.1.5",
    description = "X Display Manager Control Protocol library",
    license = "MIT",
    homepage = "https://gitlab.freedesktop.org/xorg/lib/libXdmcp",
    abi_surface = "c",
    source = {
        url = "https://www.x.org/archive/individual/lib/libXdmcp-1.1.5.tar.xz",
        sha256 = "d8a5222828c3adab70adf69a5583f1d32eb5ece04304f7f8392b6a353aa2228c",
        strip = 1,
    },
    dependencies = { "xorgproto--xorg" },
    pre_build = function(ctx)
        -- glibc 2.36+ declares arc4random_buf in <stdlib.h> under _DEFAULT_SOURCE;
        -- C99 triplet facts report arc4random_buf=no, so pass HAVE_ARC4RANDOM_BUF=1
        -- so Key.c uses libc's arc4random_buf rather than a conflicting static fallback.
        local prev = ctx.env.CPPFLAGS or ""
        if not prev:find("HAVE_ARC4RANDOM_BUF", 1, true) then
            ctx.env.CPPFLAGS = (prev ~= "" and (prev .. " ") or "") .. "-DHAVE_ARC4RANDOM_BUF=1"
        end
    end,
    autotools = {
        args = { "--disable-docs", "--disable-unit-tests" },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "Xdmcp" }
    },
}
