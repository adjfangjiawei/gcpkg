-- ncurses-tinfo 6.5 -- atomic ncurses-suite libtinfo component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.autotools {
    autotools = { args = {} },
    post_install = function(ctx)
        local libdir = util.join(ctx.prefix, "lib")
        for _, other in ipairs({ "ncurses", "panel", "menu", "form" }) do
            for _, f in ipairs(fs.listdir(libdir) or {}) do
                if f:match("^lib" .. other .. "w?[%._]") then
                    fs.rm(util.join(libdir, f))
                end
            end
            fs.rm(util.join(libdir, "pkgconfig", other .. ".pc"))
            fs.rm(util.join(libdir, "pkgconfig", other .. "w.pc"))
        end
        for _, f in ipairs(fs.listdir(libdir) or {}) do
            if f:match("_g%.a$") then fs.rm(util.join(libdir, f)) end
        end
        if fs.isfile(util.join(libdir, "libtinfow.a")) and not fs.isfile(util.join(libdir, "libtinfo.a")) then
            ctx.exec({ "ln", "-sf", "libtinfow.a", util.join(libdir, "libtinfo.a") }, { log = ctx.log })
        end
    end,
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/ncursesw" }, libdirs = { "@LIBDIR@" }, libs = { "tinfo" }, binaries = {} },
}
