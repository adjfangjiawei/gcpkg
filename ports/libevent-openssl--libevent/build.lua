-- libevent-openssl 2.1.12 -- atomic libevent-suite event_openssl component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "libevent-openssl--libevent", version = "2.1.12", license = "BSD-3-Clause",
    homepage = "https://libevent.org/",
    description = "libevent atomic OpenSSL TLS bufferevent library",
    source = { url = "https://github.com/libevent/libevent/releases/download/release-2.1.12-stable/libevent-2.1.12-stable.tar.gz", strip = 1 },
    dependencies = { "libevent-core--libevent", "openssl" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "event", "event_core", "event_extra", "event_pthreads" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "event_openssl" }, binaries = {} },
}
