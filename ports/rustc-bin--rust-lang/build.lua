-- rustc-bin 1.75.0 -- atomic component of the standalone Rust toolchain.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local prefix = ctx.prefix
    local bindir = prefix .. "/bin"
    fs.mkdirs(prefix)
    ctx.exec({
        ctx.src .. "/install.sh",
        "--prefix=" .. prefix,
        "--components=rustc,rust-std-x86_64-unknown-linux-gnu",
        "--sysconfdir=" .. prefix .. "/etc",
        "--mandir=" .. prefix .. "/share/man",
        "--docdir=" .. prefix .. "/share/doc/rustc-bin",
        "--disable-ldconfig",
        "--disable-verify",
    }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    assert(fs.isfile(bindir .. "/rustc"), "gcpkg: rustc-bin: bin/rustc not found")
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "rustc-bin--rust-lang",
    version = "1.75.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://www.rust-lang.org",
    description = "Atomic Rust compiler (rustc + rust-std) standalone component",
    source = {
        url = "https://static.rust-lang.org/dist/rust-1.75.0-x86_64-unknown-linux-gnu.tar.xz",
        sha256 = "6bf166ddcad545aa26aa2d12a186454d7697133b52b7fbbd271ce3ee1ecfedc6",
        strip = 1,
    },
    dependencies = {  },
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
