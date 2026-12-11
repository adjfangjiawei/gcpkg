-- clippy-bin 1.75.0 -- atomic component of the standalone Rust toolchain.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local prefix = ctx.prefix
    local bindir = prefix .. "/bin"
    fs.mkdirs(prefix)
    ctx.exec({
        ctx.src .. "/install.sh",
        "--prefix=" .. prefix,
        "--components=clippy-preview",
        "--sysconfdir=" .. prefix .. "/etc",
        "--mandir=" .. prefix .. "/share/man",
        "--docdir=" .. prefix .. "/share/doc/clippy-bin",
        "--disable-ldconfig",
        "--disable-verify",
    }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    assert(fs.isfile(bindir .. "/cargo-clippy"), "gcpkg: clippy-bin: bin/cargo-clippy not found")
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "rust--rust-lang/clippy",
    version = "1.85.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://www.rust-lang.org",
    description = "Atomic Clippy Rust linter standalone component",
    abi_surface = "tool",
    source = {
        url = "https://static.rust-lang.org/dist/clippy-1.85.0-x86_64-unknown-linux-gnu.tar.xz",
        sha256 = "0dc3ca1708a6c9eed05d0802364377572b79ff079815b7bcbe8e3991f77c4117",
        strip = 1,
    },
    dependencies = { "rust--rust-lang/rustc" },
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
