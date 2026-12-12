-- Rust unified toolchain port: supports host external binary (`binary`, default)
-- and self-contained standalone atomic binaries (`standalone`: rustc-bin + cargo-bin).
-- Both modes coexist side by side in the same store with distinct variant keys.
local external = require("gcpkg.build.external")

local spec = external.declare {
    sdk = {
        env = "GCPKG_RUST_HOME",
        alt_env = { "CARGO_HOME", "RUSTUP_HOME" },
        default = (os.getenv("HOME") or "") .. "/.cargo",
        url = "https://rustup.rs",
        probe = { "bin/cargo", "bin/rustc" },
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "bin" },
    },
}

local origBuild = spec.build
spec.build = function(ctx)
    if ctx.features and ctx.features.enabled and ctx.features.enabled["standalone"] then
        return {
            meta = true,
            scope = "store",
            system_effects = {},
            includes = {},
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end
    return origBuild(ctx)
end

return spec
