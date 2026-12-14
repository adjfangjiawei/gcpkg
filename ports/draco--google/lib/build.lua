-- libdraco 1.5.7 -- atomic Draco 3D mesh & point-cloud compression library (no CLI tools).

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
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Disable CLI executable targets so libdraco builds only the library.
        local cm = ctx.src .. "/CMakeLists.txt"
        local text = fs.read(cm)
        if text and not text:find("gcpkg_libdraco_no_tools", 1, true) then
            local patched = text:gsub(
                "# Draco app targets%..-#%s*draco_setup_install_target",
                "# gcpkg_libdraco_no_tools\n  draco_setup_install_target",
                1)
            if patched == text then
                patched = text:gsub(
                    "# Draco app targets%..-draco_setup_install_target%(%)",
                    "# gcpkg_libdraco_no_tools\n  draco_setup_install_target()",
                    1)
            end
            fs.write(cm, patched)
        end
        local inst = ctx.src .. "/cmake/draco_install.cmake"
        local itext = fs.read(inst)
        if itext and not itext:find("gcpkg_libdraco_no_tools", 1, true) then
            local ipatched = itext
                :gsub('install%(TARGETS draco_decoder DESTINATION "%${bin_path}"%)',
                      '# gcpkg_libdraco_no_tools: draco_decoder moved to draco-tools')
                :gsub('install%(TARGETS draco_encoder DESTINATION "%${bin_path}"%)',
                      '# gcpkg_libdraco_no_tools: draco_encoder moved to draco-tools')
            fs.write(inst, ipatched)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "draco" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
