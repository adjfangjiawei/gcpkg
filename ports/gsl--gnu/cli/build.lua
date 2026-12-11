-- gsl-cli 2.8 -- atomic GSL CLI tools (gsl-histogram, gsl-randist) linked against libgsl.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "gsl--gnu/cli",
    version = "2.8",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/gsl/",
    description = "Atomic GSL CLI utilities (gsl-histogram, gsl-randist) linked against libgsl",
    source = {
        url = "https://ftp.gnu.org/gnu/gsl/gsl-2.8.tar.gz",
        sha256 = "6a99eeed15632c6354895b1dd542ed5a855c0f15d9ad1326c6fe2b2c9e423190",
        strip = 1,
    },
    dependencies = { "gsl--gnu/lib" },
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
