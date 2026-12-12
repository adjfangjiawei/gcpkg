-- llvm-targetparser 19.1.7 -- atomic LLVM component port (LLVMTargetParser).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local fs = require("gcpkg.fs")
        local util = require("gcpkg.util")
        local tg = ctx.dep("llvm-tablegen")
        local tblgen = tg and util.join(tg.prefix, "bin", "llvm-min-tblgen") or "llvm-min-tblgen"
        local incDir = util.join(ctx.src, "include")
        local tpDir = util.join(incDir, "llvm", "TargetParser")
        fs.mkdirs(tpDir)
        local jobs = {
            { td = "lib/Target/ARM/ARM.td", flag = "-gen-arm-target-def", idir = "lib/Target/ARM", out = "ARMTargetParserDef.inc" },
            { td = "lib/Target/AArch64/AArch64.td", flag = "-gen-arm-target-def", idir = "lib/Target/AArch64", out = "AArch64TargetParserDef.inc" },
            { td = "lib/Target/RISCV/RISCV.td", flag = "-gen-riscv-target-def", idir = "lib/Target/RISCV", out = "RISCVTargetParserDef.inc" },
        }
        for _, j in ipairs(jobs) do
            ctx.exec({
                tblgen, j.flag,
                "-I", incDir,
                "-I", util.join(ctx.src, j.idir),
                util.join(ctx.src, j.td),
                "-o", util.join(tpDir, j.out),
            }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        end
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMTargetParser",
            subdir = "lib/TargetParser",
            headers = { "llvm/TargetParser" },
            dep_libs = { { dep = "llvm/support", lib = "LLVMSupport" }, { dep = "llvm/demangle", lib = "LLVMDemangle" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMTargetParser" },
        link_flags = {},
        binaries = {},
    },
}
