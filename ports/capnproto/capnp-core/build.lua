-- capnp-core 1.1.0 -- atomic capnproto-suite capnp component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = { HAS_CXX14 = "1" } },
    post_install = function(ctx)
        for _, other in ipairs({ "kj", "kj-async", "kj-http", "kj-gzip", "kj-tls", "kj-test", "capnp-rpc", "capnp-json", "capnp-websocket", "capnpc" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "capnp" }, link_flags = { "-lpthread" }, binaries = { "@PREFIX@/bin" } },
}
