-- libfdisk 2.40.2 -- atomic util-linux-suite libfdisk component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.autotools {
    name = "libfdisk--util-linux", version = "2.40.2", license = "BSD-3-Clause",
    homepage = "https://github.com/util-linux/util-linux",
    description = "util-linux atomic libfdisk GPT/MBR partition table library",
    source = { url = "https://www.kernel.org/pub/linux/utils/util-linux/v2.40/util-linux-2.40.2.tar.xz", strip = 1 },
    dependencies = { "libuuid--util-linux", "libblkid--util-linux" },
    autotools = { args = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "uuid", "blkid", "mount", "smartcols" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", other .. ".pc"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "fdisk" }, binaries = {} },
}
