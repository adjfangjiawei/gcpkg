-- cargo-bin 1.75.0 -- atomic component of the standalone Rust toolchain.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local prefix = ctx.prefix
    local bindir = prefix .. "/bin"
    fs.mkdirs(prefix)
    ctx.exec({
        ctx.src .. "/install.sh",
        "--prefix=" .. prefix,
        "--components=cargo",
        "--sysconfdir=" .. prefix .. "/etc",
        "--mandir=" .. prefix .. "/share/man",
        "--docdir=" .. prefix .. "/share/doc/cargo-bin",
        "--disable-ldconfig",
        "--disable-verify",
    }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    assert(fs.isfile(bindir .. "/cargo"), "gcpkg: cargo-bin: bin/cargo not found")
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "rust--rust-lang/cargo",
    version = "1.85.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://www.rust-lang.org",
    description = "Atomic Cargo package manager standalone component",
    abi_surface = "tool",
    source = {
        url = "https://static.rust-lang.org/dist/cargo-1.85.0-x86_64-unknown-linux-gnu.tar.xz",
        sha256 = "0aff33b57b0e0b102d762a2b53042846c1ca346cff4b7bd96b5c03c9e8e51d81",
        strip = 1,
    },
    dependencies = { "rust--rust-lang/rustc" },
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
