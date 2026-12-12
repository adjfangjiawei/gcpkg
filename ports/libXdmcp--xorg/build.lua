-- X Display Manager Control Protocol library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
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
