-- GNU Binutils (`ports/binutils--gnu`) (Boundaries #12, #42).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            local facts = yaml.parse(ctx.fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
            return ext.bind_external(ctx, {
                binaries = facts.required_binaries or { "ar", "ranlib", "nm", "strip", "ld", "as" },
                optional_binaries_list = facts.optional_binaries or {},
                version_cmd = { "ld", "--version" },
                version_pattern = "([%d]+%.[%d]+[%.%d]*)",
            })
        elseif ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
        end
        local recipe = ctx.use("plugins/recipe")
        local spec = recipe.define {
            kind = "autotools",
            autotools = {
                args = {
                    "--disable-nls",
                    "--disable-werror",
                    "--disable-gdb",
                    "--disable-gprofng",
                    "--with-system-zlib",
                },
            },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
