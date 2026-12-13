-- GNU Coreutils (`ports/coreutils--gnu`) (Boundaries #12, #42).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            local facts = yaml.parse(ctx.fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
            return ext.bind_external(ctx, {
                binaries = facts.required_binaries or { "sha256sum" },
                optional_binaries_list = facts.optional_binaries or {},
                version_cmd = { "sha256sum", "--version" },
                version_pattern = "coreutils%) ([%d%.]+)",
            })
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local recipe = ctx.use("plugins/recipe")
        local spec = recipe.define {
            kind = "autotools",
            autotools = {
                args = { "--disable-nls", "--without-selinux", "--without-gmp" },
                env = { FORCE_UNSAFE_CONFIGURE = "1" },
            },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
