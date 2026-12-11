-- ocaml/opam 2.6.1 -- Source-based package manager for OCaml.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local net = require("gcpkg.net")

return recipe.define {
    name = "ocaml/opam",
    version = "2.6.1",
    license = "LGPL-2.1-only WITH OCaml-LGPL-linking-exception",
    homepage = "https://opam.ocaml.org",
    description = "opam OCaml package manager CLI",
    abi_surface = "tool",
    dependencies = { "ocaml/compiler" },
    build = function(ctx)
        local ver = ctx.version or "2.6.1"
        local arch = (ctx.arch == "aarch64" or ctx.arch == "arm64") and "arm64" or "x86_64"
        local url = string.format("https://github.com/ocaml/opam/releases/download/%s/opam-%s-%s-linux", ver, ver, arch)
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local dst = util.join(bindir, "opam")
        net.download(url, dst, { log = ctx.log })
        ctx.exec({ "chmod", "+x", dst }, { log = ctx.log })
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
