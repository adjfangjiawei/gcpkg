-- gsl-cli 2.8 -- atomic GSL CLI tools (gsl-histogram, gsl-randist) linked against libgsl.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local libgsl = assert(ctx.dep("gsl--gnu/lib"), "gcpkg: gsl-cli requires libgsl")
        local inc = util.join(libgsl.prefix, "include")
        local libdir = util.join(libgsl.prefix, "lib")
        local cc = ctx.env.CC or "cc"
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        local cfgDir = util.join(ctx.src, "_gcpkg_cfg")
        fs.mkdirs(cfgDir)
        fs.write(util.join(cfgDir, "config.h"), '#define VERSION "2.8"\n#define HAVE_DECL_ISFINITE 1\n')
        for _, name in ipairs({ "gsl-histogram", "gsl-randist" }) do
            ctx.exec({
                cc, "-O2",
                "-I" .. cfgDir,
                "-I" .. inc,
                util.join(ctx.src, name .. ".c"),
                "-L" .. libdir,
                "-Wl,-rpath," .. libdir,
                "-lgsl", "-lgslcblas", "-lm",
                "-o", util.join(bindir, name),
            }, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
