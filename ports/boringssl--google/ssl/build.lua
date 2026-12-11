-- boringssl-ssl 0.20250114.0 -- atomic Chromium BoringSSL libssl component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "boringssl--google/ssl", version = "0.20250114.0", license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Chromium BoringSSL atomic libssl TLS 1.3 / QUIC library",
    source = { url = "https://codeload.github.com/google/boringssl/tar.gz/refs/tags/0.20250114.0", strip = 1 },
    dependencies = { "boringssl--google/crypto" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "crypto", "pki", "decrepit" }) do
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".a"))
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".so"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "ssl" }, link_flags = { "-lpthread" }, binaries = {} },
}
