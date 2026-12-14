-- LLVM Project Top-Level Umbrella (`ports/llvm-project`) (Section 5 & Boundary #31).
-- Strictly a Tier-2 leaf in `external`/`binary`/`apt` modes (ZERO dependency on `drivers/clang`!).
-- In `source` mode, acts as a zero-rebuild umbrella composing the selected atomic subprojects.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        elseif ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
        elseif ctx.mode == "binary" then
            local acq = ctx.use("plugins/acquire/source-acquire")
            local extracted = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })
            ctx.fs.copy_tree(extracted, ctx.prefix)
            return {
                binaries = { util.join(ctx.prefix, "bin") },
                includes = ctx.fs.isdir(util.join(ctx.prefix, "include")) and { util.join(ctx.prefix, "include") } or {},
                libdirs = ctx.fs.isdir(util.join(ctx.prefix, "lib")) and { util.join(ctx.prefix, "lib") } or {},
                libs = {},
            }
        end
        -- `mode=source`: zero-rebuild umbrella over atomic subprojects
        return { meta = true, scope = "store", includes = {}, libdirs = {}, libs = {}, binaries = {} }
    end,
}
