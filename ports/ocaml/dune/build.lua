-- ocaml/dune 3.25.0 -- Composable build system for OCaml projects.
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return recipe.define {
    build = function(ctx)
        ctx.exec({ "ocaml", "boot/bootstrap.ml" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "./_boot/dune.exe", "build", "dune.install", "--release", "--profile", "dune-bootstrap" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "./_boot/dune.exe", "install", "--prefix=" .. ctx.prefix, "--libdir=" .. util.join(ctx.prefix, "lib"), "dune" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        return { includes = {}, libdirs = { util.join(ctx.prefix, "lib") }, libs = {}, binaries = { util.join(ctx.prefix, "bin") } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
