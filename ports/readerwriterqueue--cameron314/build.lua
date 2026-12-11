-- readerwriterqueue 1.0.6 -- gcpkg port definition.
-- Header-only SPSC C++ queue; two real upstream test TUs are compiled for compdb.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return {
    name = "readerwriterqueue--cameron314",
    version = "1.0.6",
    license = "BSD-2-Clause",
    homepage = "https://github.com/cameron314/readerwriterqueue",
    description = "Header-only single-producer single-consumer C++ queue",
    source = {
        url = "https://codeload.github.com/cameron314/readerwriterqueue/tar.gz/refs/tags/v1.0.6",
        sha256 = "fc68f55bbd49a8b646462695e1777fb8f2c0b4f342d5e6574135211312ba56c1",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local compileTests = ctx.option and ctx.option("compile_tests", true)
        if compileTests ~= false then
            local bt = ctx.build_type and ctx.build_type() or "Release"
            local optFlag = (bt == "Debug") and "-O0" or ((bt == "MinSizeRel") and "-Os" or "-O2")
            local std = ctx.option and ctx.option("cxx_standard", "c++11") or "c++11"
            local extraArgs = ctx.all_args and ctx.all_args() or {}
            local function compile(src, args, cxx)
                local obj = util.join(ctx.build_dir, util.basename(src):gsub("%.", "_") .. ".o")
                local cmd = { cxx and ctx.compiler.wrapper_cxx or ctx.compiler.wrapper_cc,
                              "-c", optFlag }
                if bt == "Debug" or bt == "RelWithDebInfo" then cmd[#cmd + 1] = "-g" end
                for _, a in ipairs(args) do cmd[#cmd + 1] = a end
                for _, a in ipairs(extraArgs) do cmd[#cmd + 1] = a end
                cmd[#cmd + 1] = util.join(ctx.src, src)
                cmd[#cmd + 1] = "-o"
                cmd[#cmd + 1] = obj
                ctx.record({ directory = ctx.src, file = util.join(ctx.src, src),
                             arguments = cmd, output = obj, tag = ctx.key })
                ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
                return obj
            end
            local common = util.join(ctx.src, "tests/common")
            local baseFlags = { "-std=" .. tostring(std), "-pthread", "-I", ctx.src, "-I", common }
            if bt ~= "Debug" then baseFlags[#baseFlags + 1] = "-DNDEBUG" end
            compile("tests/unittests/unittests.cpp", baseFlags, true)
            compile("tests/common/simplethread.cpp", baseFlags, true)
        end
        local dest = util.join(incdir, "readerwriterqueue")
        fs.mkdirs(dest)
        for _, name in ipairs({ "atomicops.h", "readerwriterqueue.h",
                                "readerwritercircularbuffer.h" }) do
            ctx.exec({ "cp", "-a", util.join(ctx.src, name), dest }, { log = ctx.log })
        end
        return {
            includes = { dest, incdir }, libdirs = { libdir },
            libs = {}, binaries = {},
        }
    end,
}
