-- capnp-json 1.1.0 -- atomic capnproto-suite capnp-json component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "capnp-json", version = "1.1.0", license = "MIT",
    homepage = "https://capnproto.org/",
    description = "Cap'n Proto atomic JSON codec bridge library",
    source = { url = "https://codeload.github.com/capnproto/capnproto/tar.gz/refs/tags/v1.1.0", strip = 1 },
    dependencies = { "capnp-core" },
    cmake = { generator = "Ninja", defines = { HAS_CXX14 = "1" } },
    post_install = function(ctx)
        for _, other in ipairs({ "kj", "kj-async", "kj-http", "kj-gzip", "kj-tls", "kj-test", "capnp", "capnp-rpc", "capnp-websocket", "capnpc" }) do
            for _, f in ipairs(fs.listdir(util.join(ctx.prefix, "lib")) or {}) do
                if f:match("^lib" .. other .. "[%.]") or f == ("lib" .. other .. ".a") or f == ("lib" .. other .. ".so") then
                    fs.rm(util.join(ctx.prefix, "lib", f))
                end
            end
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "capnp-json" }, binaries = {} },
}
