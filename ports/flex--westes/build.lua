-- flex 2.6.4 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.autotools {
    name = "flex--westes",
    version = "2.6.4",
    license = "BSD-2-Clause",
    homepage = "https://github.com/westes/flex",
    description = "Fast lexical analyzer generator (lex-compatible)",
    abi_surface = "tool",
    source = {
        url = "https://github.com/westes/flex/releases/download/v2.6.4/flex-2.6.4.tar.gz",
        strip = 1,
    },
    dependencies = { "m4--gnu" },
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
