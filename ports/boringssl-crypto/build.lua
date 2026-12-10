-- boringssl-crypto 0.20250114.0 -- atomic Chromium BoringSSL libcrypto component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "boringssl-crypto", version = "0.20250114.0", license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Chromium BoringSSL atomic libcrypto cryptography library (zero deps)",
    source = { url = "https://codeload.github.com/google/boringssl/tar.gz/refs/tags/0.20250114.0", strip = 1 },
    dependencies = {  },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        fs.rm(util.join(ctx.prefix, "bin"))
        for _, other in ipairs({ "ssl", "pki", "decrepit" }) do
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".a"))
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".so"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "crypto" }, link_flags = { "-lpthread" }, binaries = {} },
}
