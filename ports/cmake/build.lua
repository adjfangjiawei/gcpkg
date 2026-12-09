-- cmake 3.31.6 -- gcpkg port definition.
-- Built from Kitware's bootstrap (no upstream patch). Exported as a tool port: dependents get its bin/ prepended to PATH.



return {
    name = "cmake",
    version = "3.31.6",
    description = "CMake build system itself, built from source via ./bootstrap",
    license = "BSD-3-Clause",
    homepage = "https://cmake.org",
    source = {
        url = "https://cmake.org/files/v3.31/cmake-3.31.6.tar.gz",
        sha256 = "653427f0f5014750aafff22727fb2aa60c6c732ca91808cfb78ce22ddd9e55f0",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local util = require("gcpkg.util")
        local opt = ctx.options or {}
        local mopts = ctx.manifest_options or {}
        local j = tostring(ctx.jobs or 4)
        local baseArgs = { "--prefix=" .. ctx.prefix, "--parallel=" .. j }
        local bootArgs = util.concat({ "./bootstrap" }, ctx.all_args(baseArgs))
        ctx.exec(bootArgs, { cwd = ctx.src, log = ctx.log })
        local vars = util.merge(mopts.vars or {}, mopts.override_vars or {}, opt.vars or {})
        local makeVars = {}
        for _, k in ipairs(util.keys(vars)) do makeVars[#makeVars + 1] = k .. "=" .. tostring(vars[k]) end
        ctx.exec(util.concat({ "make", "-j" .. j }, makeVars, opt.targets or {}), { cwd = ctx.src, log = ctx.log })
        ctx.exec(util.concat({ "make", opt.install_target or "install" }, makeVars), { cwd = ctx.src, log = ctx.log })
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = {},
            binaries = { ctx.prefix .. "/bin" },
        }
    end,
}
