-- blend2d master -- gcpkg port definition (tracks upstream master in lockstep with asmjit).

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local _spec = (function()
return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local arch = (ctx and ctx.target_facts and ctx.target_facts.arch) or "x86_64"
            return {
                CMAKE_CXX_STANDARD = "20",
                BLEND2D_TARGET_ARCH_X86_64 = (arch == "x86_64" or arch == "amd64") and "1" or "0",
                BLEND2D_TARGET_ARCH_AARCH64 = (arch == "aarch64" or arch == "arm64") and "1" or "0",
                BLEND2D_TARGET_ARCH_X86 = (arch == "x86" or arch == "i386" or arch == "i686") and "1" or "0",
                BLEND2D_TARGET_ARCH_AARCH32 = (arch == "arm" or arch == "armv7l") and "1" or "0",
            }
        end,
    },
    exports = function(ctx)
        return {
            includes = { "@PREFIX@/include" },
            libdirs = { "@LIBDIR@" },
            libs = { "blend2d" },
            defines = ctx.features.enabled["static"] and { "BL_STATIC" } or {},
            link_flags = { "-lpthread", "-lm" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
