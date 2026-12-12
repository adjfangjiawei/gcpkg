-- Pure build procedure for lodepng--lvandeve/cli (`bin/pngdetail` linking lodepng/core + lodepng/util).
local recipe = require("gcpkg.recipe")
local optionsMod = require("gcpkg.options")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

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
