-- flex 2.6.4 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    pre_build = function(ctx)
        -- Avoid recursing into `tests` (where `tableopts.sh > tableopts.am`
        -- triggers missing `automake-1.15` on release tarballs) and `doc`.
        local mfin = util.join(ctx.src, "Makefile.in")
        local txt = fs.read(mfin)
        if txt then
            txt = txt:gsub("SUBDIRS =[^\n]*\n%s+src%s*\\\n%s+doc%s*\\\n%s+examples%s*\\\n%s+po%s*\\\n%s+tests%s*\\\n%s+tools", "SUBDIRS = src")
            fs.write(mfin, txt)
        end
    end,
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}
