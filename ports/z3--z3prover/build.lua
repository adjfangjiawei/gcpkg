-- z3 4.14.1 -- gcpkg port definition.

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
    pre_build = function(ctx)
        -- target_arch_detect.cmake relies on try_run compile-error output, which is
        -- bypassed under no-try-compile; fall back to CMAKE_SYSTEM_PROCESSOR.
        local arch_cmake = ctx.src .. "/cmake/target_arch_detect.cmake"
        local txt = gcpkg.fs.read(arch_cmake)
        if not txt:find("GCPKG_ARCH_FALLBACK", 1, true) then
            txt = txt:gsub(
                'set%(%${OUTPUT_VAR} "%${arch}" PARENT_SCOPE%)',
                'if(NOT arch)\n    set(arch "${CMAKE_SYSTEM_PROCESSOR}") # GCPKG_ARCH_FALLBACK\n  endif()\n  set(${OUTPUT_VAR} "${arch}" PARENT_SCOPE)'
            )
            gcpkg.fs.write(arch_cmake, txt)
        end
    end,
    cmake = {
        defines = {
            BUILTIN_ATOMIC = "1",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "z3" },
        link_flags = { "-lpthread", "-lm" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
