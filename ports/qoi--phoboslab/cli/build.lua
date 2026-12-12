-- Pure build procedure for qoi--phoboslab/cli (`qoiconv` PNG <-> QOI CLI tool).
-- Reuses store-installed qoi--phoboslab/headers, stb--nothings/image, and stb--nothings/image-write.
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
        local baseFlags = util.concat(opt_flags_for(ctx.build_type and ctx.build_type()), { "-std=c99" })
        if opt.cflags and tostring(opt.cflags) ~= "" then
            for tok in tostring(opt.cflags):gmatch("%S+") do
                baseFlags[#baseFlags + 1] = tok
            end
        end
        local cflags = optionsMod.apply_args(baseFlags, opt)
        local ccBin = (ctx.compiler and ctx.compiler.cc) or (ctx.env and ctx.env.CC) or "clang"

        cc.executable {
            cxx = false,
            sources = { util.join(ctx.src, "qoiconv.c") },
            output = util.join(binDir, "qoiconv"),
            outdir = util.join(ctx.build_dir, "obj"),
            includes = util.concat({ ctx.src }, ctx.includes or {}),
            libdirs = ctx.libdirs or {},
            libs = util.concat(ctx.libs or {}, { "m" }),
            link_flags = ctx.link_flags or {},
            defines = ctx.defines or {},
            flags = cflags,
            cwd = ctx.src,
            compiler = ccBin,
            exec = ctx.exec,
            record = ctx.record,
            log = ctx.log,
            tag = "qoi:qoiconv",
        }

        local lp = util.join(ctx.src, "LICENSE")
        if fs.isfile(lp) then
            local docDir = util.join(ctx.prefix, "share", "doc", "qoiconv")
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
