-- CPython Interpreter & libpython (`ports/python`) (Boundary #7 & #41).
-- Embeds pure relative `$ORIGIN/../lib` RPATH in source builds so relocated python3 always finds libpython!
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
        end

        local recipe = ctx.use("plugins/recipe")
        local mm = tostring(ctx.version or "3.12"):match("^(%d+%.%d+)") or "3.12"
        local spec = recipe.define {
            kind = "autotools",
            autotools = { args = { "--with-ensurepip=no", "--enable-ipv6" } },
            pre_build = function(c)
                local targetOs = (c.target_facts and c.target_facts.os) or "linux"
                local rpathFlag = (targetOs == "macos") and "-Wl,-rpath,@loader_path/../lib" or "-Wl,-rpath,$ORIGIN/../lib"
                c.env.LDFLAGS = (c.env.LDFLAGS and c.env.LDFLAGS ~= "") and (c.env.LDFLAGS .. " " .. rpathFlag) or rpathFlag
                c.env.CFLAGS = (c.env.CFLAGS and c.env.CFLAGS ~= "") and (c.env.CFLAGS .. " -fPIC") or "-fPIC"
            end,
            exports = function(c)
                return {
                    includes = { util.join(c.prefix, "include", "python" .. mm) },
                    libdirs = { util.join(c.prefix, "lib") },
                    libs = { "python" .. mm },
                    binaries = { util.join(c.prefix, "bin") },
                }
            end,
        }
        return spec.build(ctx)
    end,
}
