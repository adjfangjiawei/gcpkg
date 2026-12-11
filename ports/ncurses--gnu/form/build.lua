-- ncurses-form 6.5 -- atomic ncurses-suite libform component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.autotools {
    name = "ncurses--gnu/form", version = "6.5", license = "MIT",
    homepage = "https://invisible-island.net/ncurses/",
    description = "ncurses atomic terminal form input widget library",
    source = { url = "https://ftp.gnu.org/gnu/ncurses/ncurses-6.5.tar.gz", strip = 1 },
    dependencies = { "ncurses--gnu/core" },
    autotools = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "tinfo", "ncurses", "panel", "menu" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "form" }, binaries = {} },
}
