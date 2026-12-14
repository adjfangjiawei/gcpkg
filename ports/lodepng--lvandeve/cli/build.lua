-- Pure build procedure for lodepng--lvandeve/cli (`bin/pngdetail` linking lodepng/core + lodepng/util).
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
        local optionsMod = ctx.use("plugins/recipe").options
        local fs = ctx.fs
        local cc = (ctx.has and ctx.has("plugins/systems/cc")) and ctx.use("plugins/systems/cc") or nil
        local _spec = (function()
local function opt_flags_for(bt)
    local l = tostring(bt or "Release"):lower()
    if l == "debug" then return { "-O0", "-g" }
    elseif l == "relwithdebinfo" then return { "-O2", "-g" }
    elseif l == "minsizerel" then return { "-Os" }
    end
    return { "-O2" }
end

return recipe.define {
    kind = "cc",
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
    build = function(ctx)
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)

        local opt = ctx.options or {}
        local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c++17" })
        if opt.cxxflags and tostring(opt.cxxflags) ~= "" then
            for tok in tostring(opt.cxxflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
        end
        local flags = optionsMod.apply_args(baseFlags, opt)
        local cxxBin = (ctx.compiler and ctx.compiler.cxx) or (ctx.env and ctx.env.CXX) or "clang++"

        local rpathFlags = { "-Wl,-rpath,$ORIGIN/../lib" }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                rpathFlags[#rpathFlags + 1] = "-Wl,-rpath,$ORIGIN/../../" .. util.basename(d.prefix) .. "/lib"
            end
        end

        cc.executable {
            cxx = true,
            sources = { util.join(ctx.src, "pngdetail.cpp") },
            output = util.join(binDir, "pngdetail"),
            outdir = util.join(ctx.build_dir, "obj"),
            includes = util.concat({ ctx.src }, ctx.includes or {}),
            libdirs = ctx.libdirs or {},
            libs = { "lodepng_util", "lodepng" },
            link_flags = util.concat(ctx.link_flags or {}, rpathFlags),
            defines = ctx.defines or {},
            flags = flags,
            cwd = ctx.src,
            compiler = cxxBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "lodepng:pngdetail",
        }

        local lp = util.join(ctx.src, "LICENSE")
        if fs.isfile(lp) then
            local docDir = util.join(ctx.prefix, "share", "doc", "pngdetail")
            fs.mkdirs(docDir)
            fs.write(util.join(docDir, "LICENSE"), fs.read(lp))
        end

        return {
            includes = {},
            libdirs = {},
            libs = {},
            binaries = { binDir },
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
