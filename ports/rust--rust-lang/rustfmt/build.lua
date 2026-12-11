-- rustfmt-bin 1.75.0 -- atomic component of the standalone Rust toolchain.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")

local function build(ctx)
    local prefix = ctx.prefix
    local bindir = prefix .. "/bin"
    fs.mkdirs(prefix)
    ctx.exec({
        ctx.src .. "/install.sh",
        "--prefix=" .. prefix,
        "--components=rustfmt-preview",
        "--sysconfdir=" .. prefix .. "/etc",
        "--mandir=" .. prefix .. "/share/man",
        "--docdir=" .. prefix .. "/share/doc/rustfmt-bin",
        "--disable-ldconfig",
        "--disable-verify",
    }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
    assert(fs.isfile(bindir .. "/rustfmt"), "gcpkg: rustfmt-bin: bin/rustfmt not found")
    return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir }, defines = {}, link_flags = {}, compdb_files = {} }
end

return recipe.define {
    name = "rust--rust-lang/rustfmt",
    version = "1.85.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://www.rust-lang.org",
    description = "Atomic rustfmt code formatter standalone component",
    abi_surface = "tool",
    source = {
        url = "https://static.rust-lang.org/dist/rustfmt-1.85.0-x86_64-unknown-linux-gnu.tar.xz",
        sha256 = "99e3bc5f77720bac977a84444428b9162b242031d2cf6949bdb66ead0d3bc5f5",
        strip = 1,
    },
    dependencies = { "rust--rust-lang/rustc" },
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
