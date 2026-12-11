-- bzip2 1.0.8 -- Layer L0, hand-written Makefile (no CMake, no autotools).
-- Kept as a CUSTOM build.lua on purpose: it shows that the recipe layer is
-- optional and that any upstream build system can be driven directly.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local make = require("gcpkg.build.make")

return {
    name = "bzip2--sourceware",
    version = "1.0.8",
    description = "bzip2 / libbz2 lossless compression library",
    license = "bzip2-1.0.6",
    homepage = "https://sourceware.org/bzip2/",
    source = {
        url = "https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz",
        sha256 = "ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269",
        strip = 1,
    },
    dependencies = {},

    build = function(ctx)
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local bt = ctx.build_type and ctx.build_type() or nil
        local cflags = (bt and tostring(bt):lower() == "debug") and "-fPIC -O0 -g" or "-fPIC -O2 -g"
        if ctx.env.CFLAGS and ctx.env.CFLAGS ~= "" then
            cflags = cflags .. " " .. ctx.env.CFLAGS
        end
        local vars = util.merge({
            CC = ctx.compiler.wrapper_cc,
            CFLAGS = cflags,
            PREFIX = ctx.prefix,
        }, mo.vars or {}, opt.vars or {})
        local runTests = ctx.option and ctx.option("tests", true)
        local targets = opt.targets or { "libbz2.a", "bzip2", "bzip2recover" }
        if not opt.targets and runTests ~= false and not ctx.features.enabled["no-tests"] and not opt.skip_tests then
            targets[#targets + 1] = "test"
        end
        make.run {
            cwd = ctx.src, exec = ctx.exec, log = ctx.log, jobs = ctx.jobs,
            vars = vars, targets = targets,
        }
        make.run {
            cwd = ctx.src, exec = ctx.exec, log = ctx.log, jobs = ctx.jobs,
            vars = vars, targets = { opt.install_target or "install" },
        }

        local linkage = ctx.linkage and ctx.linkage() or nil
        if ctx.features.enabled.shared or linkage == "shared" or linkage == "both" then
            ctx.exec({ "make", "-f", "Makefile-libbz2_so",
                       "CC=" .. ctx.compiler.wrapper_cc, "CFLAGS=" .. vars.CFLAGS })
            local lib = util.join(ctx.prefix, "lib")
            fs.mkdirs(lib)
            local soName = "libbz2.so." .. tostring(ctx.version or "1.0.8")
            if not fs.isfile(util.join(ctx.src, soName)) then
                for _, entry in ipairs(fs.listdir(ctx.src) or {}) do
                    if entry:match("^libbz2%.so%.%d+%.%d+%.%d+$") then soName = entry break end
                end
            end
            ctx.exec({ "cp", soName, lib .. "/" })
            ctx.exec({ "ln", "-sf", soName, util.join(lib, "libbz2.so.1.0") })
            ctx.exec({ "ln", "-sf", "libbz2.so.1.0", util.join(lib, "libbz2.so") })
        end

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "bz2" },
            binaries = { util.join(ctx.prefix, "bin") },
        }
    end,
}
