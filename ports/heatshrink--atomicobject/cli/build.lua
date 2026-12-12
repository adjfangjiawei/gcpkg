-- Pure build procedure for heatshrink--atomicobject/cli (`bin/heatshrink` linking heatshrink--atomicobject/lib).
local recipe = require("gcpkg.recipe")
local optionsMod = require("gcpkg.options")
local atomic = require("gcpkg.atomic")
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
        local verStr = tostring(ctx.version or "0.4.1"):gsub("^v", "")
        atomic.check_version_range(ctx.name, verStr, "0.3.0", "1.99.99")
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(binDir)

        local opt = ctx.options or {}
        local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c99" })
        if opt.cflags and tostring(opt.cflags) ~= "" then
            for tok in tostring(opt.cflags):gmatch("%S+") do baseFlags[#baseFlags + 1] = tok end
        end
        local cflags = optionsMod.apply_args(baseFlags, opt)
        local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"

        local rpathFlags = { "-Wl,-rpath,$ORIGIN/../lib" }
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.prefix and fs.isdir(util.join(d.prefix, "lib")) then
                rpathFlags[#rpathFlags + 1] = "-Wl,-rpath,$ORIGIN/../../" .. util.basename(d.prefix) .. "/lib"
            end
        end

        cc.executable {
            cxx = false,
            sources = { util.join(ctx.src, "heatshrink.c") },
            output = util.join(binDir, "heatshrink"),
            outdir = util.join(ctx.build_dir, "obj"),
            includes = util.concat({ ctx.src }, ctx.includes or {}),
            libdirs = ctx.libdirs or {},
            libs = ctx.libs or { "heatshrink" },
            link_flags = util.concat(ctx.link_flags or {}, rpathFlags),
            defines = ctx.defines or {},
            flags = cflags,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "heatshrink:cli",
        }

        local lp = util.join(ctx.src, "LICENSE")
        if fs.isfile(lp) then
            local docDir = util.join(ctx.prefix, "share", "doc", "heatshrink-cli")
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
