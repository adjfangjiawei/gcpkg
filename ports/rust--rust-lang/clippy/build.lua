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
    build = build,
    exports = { binaries = { "@PREFIX@/bin" } },
}
