-- dtolnay/ryu 1.0.18 -- demonstrates recipe.cargo / gcpkg.build.cargo.
-- cargo/rustc come from the `rust` external tool port on PATH. The crate is
-- built unmodified; artifacts are copied into <prefix>/lib and <prefix>/bin.
-- Rust crates are linked with cargo (rlib), not with the C linker, so no
-- `libs` are exported. STATIC VALIDATION ONLY in this sandbox (no rustc).
local recipe = require("gcpkg.recipe")
return recipe.cargo {
    cargo = { args = {} },
    exports = {
        includes = {},
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
