-- yasm 1.3.0 -- modular x86/x86_64 assembler.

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
        -- Yasm 1.3.0 CMake scripts read deprecated target LOCATION property (CMP0026).
        local macros = ctx.src .. "/cmake/modules/YasmMacros.cmake"
        local mtxt = gcpkg.fs.read(macros)
        mtxt = mtxt
            :gsub("get_target_property%(_tmp_GENPERF_EXE genperf LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_GENPERF_EXE}", "COMMAND $<TARGET_FILE:genperf>")
            :gsub("DEPENDS %${_tmp_GENPERF_EXE}", "DEPENDS genperf")
            :gsub("get_target_property%(_tmp_RE2C_EXE re2c LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_RE2C_EXE}", "COMMAND $<TARGET_FILE:re2c>")
            :gsub("DEPENDS %${_tmp_RE2C_EXE}", "DEPENDS re2c")
            :gsub("get_target_property%(_tmp_GENMACRO_EXE genmacro LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_GENMACRO_EXE}", "COMMAND $<TARGET_FILE:genmacro>")
            :gsub("DEPENDS %${_tmp_GENMACRO_EXE}", "DEPENDS genmacro")
        gcpkg.fs.write(macros, mtxt)

        local nasm_cm = ctx.src .. "/modules/preprocs/nasm/CMakeLists.txt"
        local ntxt = gcpkg.fs.read(nasm_cm)
        ntxt = ntxt
            :gsub("get_target_property%(_tmp_GENVERSION_EXE genversion LOCATION%)%s*", "")
            :gsub("COMMAND %${_tmp_GENVERSION_EXE}", "COMMAND $<TARGET_FILE:genversion>")
            :gsub("DEPENDS %${_tmp_GENVERSION_EXE}", "DEPENDS genversion")
        gcpkg.fs.write(nasm_cm, ntxt)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "yasm" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
