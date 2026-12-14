-- cld2 -- Compact Language Detector 2 static C++ library port.
local util = require("gcpkg.util")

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
return recipe.define {
    build = function(ctx)
        local srcs = {
            "internal/cldutil.cc", "internal/cldutil_shared.cc",
            "internal/compact_lang_det.cc", "internal/compact_lang_det_hint_code.cc",
            "internal/compact_lang_det_impl.cc", "internal/debug.cc",
            "internal/fixunicodevalue.cc", "internal/generated_entities.cc",
            "internal/generated_language.cc", "internal/generated_ulscript.cc",
            "internal/getonescriptspan.cc", "internal/lang_script.cc",
            "internal/offsetmap.cc", "internal/scoreonescriptspan.cc",
            "internal/tote.cc", "internal/utf8statetable.cc",
            "internal/cld_generated_cjk_uni_prop_80.cc",
            "internal/cld2_generated_cjk_compatible.cc",
            "internal/cld_generated_cjk_delta_bi_4.cc",
            "internal/generated_distinct_bi_0.cc",
            "internal/cld2_generated_quadchrome_2.cc",
            "internal/cld2_generated_deltaoctachrome.cc",
            "internal/cld2_generated_distinctoctachrome.cc",
            "internal/cld_generated_score_quad_octa_2.cc",
        }
        local objdir = util.join(ctx.build_dir, "obj")
        fs.mkdirs(objdir)
        local objs = {}
        for _, s in ipairs(srcs) do
            local base = s:gsub("[^%w_]", "_") .. ".o"
            local obj = util.join(objdir, base)
            ctx.exec({
                ctx.cxx or "clang++", "-c", "-O2", "-fPIC", "-Wno-narrowing",
                "-I" .. util.join(ctx.src, "public"),
                "-I" .. util.join(ctx.src, "internal"),
                util.join(ctx.src, s), "-o", obj,
            }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
            objs[#objs + 1] = obj
        end
        local libdir = util.join(ctx.prefix, "lib")
        local incdir = util.join(ctx.prefix, "include", "cld2", "public")
        fs.mkdirs(libdir); fs.mkdirs(incdir)
        ctx.exec(util.concat({ ctx.ar or "llvm-ar", "rcs", util.join(libdir, "libcld2.a") }, objs), { log = ctx.log })
        ctx.exec({ "cp", "-a", util.join(ctx.src, "public") .. "/.", incdir }, { log = ctx.log })
        return { includes = { util.join(ctx.prefix, "include") }, libdirs = { libdir }, libs = { "cld2" } }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cld2" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
