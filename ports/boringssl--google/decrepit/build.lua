-- boringssl-decrepit 0.20250114.0 -- atomic Chromium BoringSSL libdecrepit component port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "boringssl--google/decrepit", version = "0.20250114.0", license = "ISC",
    homepage = "https://boringssl.googlesource.com/boringssl",
    description = "Chromium BoringSSL atomic libdecrepit OpenSSL compatibility shims",
    source = { url = "https://codeload.github.com/google/boringssl/tar.gz/refs/tags/0.20250114.0", strip = 1 },
    dependencies = { "boringssl--google/crypto", "boringssl--google/ssl" },
    cmake = { generator = "Ninja", defines = {} },
    post_install = function(ctx)
        for _, other in ipairs({ "crypto", "ssl", "pki" }) do
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".a"))
            fs.rm(util.join(ctx.prefix, "lib", "lib" .. other .. ".so"))
        end
    end,
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "decrepit" }, link_flags = { "-lpthread" }, binaries = {} },
}
