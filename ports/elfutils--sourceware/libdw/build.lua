-- libdw 0.192 -- atomic elfutils-suite libdw component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.autotools {
    name = "elfutils--sourceware/libdw", version = "0.192", license = "LGPL-3.0-or-later",
    homepage = "https://sourceware.org/elfutils/",
    description = "elfutils atomic libdw DWARF debug-info & unwinding library",
    source = { url = "https://sourceware.org/elfutils/ftp/0.192/elfutils-0.192.tar.bz2", strip = 1 },
    dependencies = { "elfutils--sourceware/libelf", "zstd--facebook" },
    autotools = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "elf", "asm" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "dw" }, binaries = {} },
}
