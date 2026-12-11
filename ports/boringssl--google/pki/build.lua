-- boringssl-pki 0.20250114.0 -- atomic Chromium BoringSSL libpki component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "boringssl--google/pki", version = "0.20250114.0", license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Chromium BoringSSL atomic libpki X.509 certificate verifier library",
    source = { url = "https://codeload.github.com/google/boringssl/tar.gz/refs/tags/0.20250114.0", strip = 1 },
    dependencies = { "boringssl--google/crypto" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "crypto", "ssl", "decrepit" }) do
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".a"))
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".so"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "pki" }, link_flags = { "-lpthread" }, binaries = {} },
}
