-- libevent-core 2.1.12 -- atomic libevent-suite event_core component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "libevent-core--libevent", version = "2.1.12", license = "BSD-3-Clause",
    homepage = "https://libevent.org/",
    description = "libevent atomic core event loop and bufferevent library",
    source = { url = "https://github.com/libevent/libevent/releases/download/release-2.1.12-stable/libevent-2.1.12-stable.tar.gz", strip = 1 },
    dependencies = {  },
    cmake = { generator = "Ninja", defines = {} },
    pre_build = function(ctx)
        -- Under _GNU_SOURCE, glibc >= 2.36 declares arc4random/arc4random_buf in <stdlib.h>.
        local evr = util.join(ctx.src, "evutil_rand.c")
        local text = fs.read(evr)
        if text then
            text = text:gsub("/%* GCPKG_GLIBC_ARC4RANDOM %*/.-#endif\r?\n#endif\r?\n#endif\r?\n", "")
            if not text:find("GCPKG_GLIBC_ARC4RANDOM_V2", 1, true) then
                local guard = [[
/* GCPKG_GLIBC_ARC4RANDOM_V2 */
#include <stdlib.h>
#if defined(__GLIBC__) && (__GLIBC__ > 2 || (__GLIBC__ == 2 && __GLIBC_MINOR__ >= 36))
#ifndef EVENT__HAVE_ARC4RANDOM
#define EVENT__HAVE_ARC4RANDOM 1
#endif
#ifndef EVENT__HAVE_ARC4RANDOM_BUF
#define EVENT__HAVE_ARC4RANDOM_BUF 1
#endif
#endif
]]
                text = text:gsub("(#include%s+\"event2/event%-config%.h\")", "%1\n" .. guard, 1)
                fs.write(evr, text)
            end
        end
    end,
    post_install = function(ctx)
        for _, other in ipairs({ "event", "event_extra", "event_pthreads", "event_openssl" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "event_core" }, binaries = {} },
}
