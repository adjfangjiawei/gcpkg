-- qhull-cli 2020.2 -- atomic Qhull CLI tools (qconvex, qdelaunay, qhalf, qhull, qvoronoi, rbox) linking libqhull.
-- Compatible upstream range: Qhull 2020.x / v8.x.
local atomic = require("gcpkg.atomic")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

local APPS = {
    { name = "qconvex",   src = "src/qconvex/qconvex_r.c" },
    { name = "qdelaunay", src = "src/qdelaunay/qdelaun_r.c" },
    { name = "qhalf",     src = "src/qhalf/qhalf_r.c" },
    { name = "qhull",     src = "src/qhull/unix_r.c" },
    { name = "qvoronoi",  src = "src/qvoronoi/qvoronoi_r.c" },
    { name = "rbox",      src = "src/rbox/rbox_r.c" },
}

return {
    name = "qhull-cli--qhull",
    version = "2020.2",
    license = "Qhull",
    homepage = "http://www.qhull.org",
    description = "Qhull CLI tools (qconvex, qdelaunay, qhalf, qhull, qvoronoi, rbox) linking atomic libqhull",
    source = {
        url = "https://codeload.github.com/qhull/qhull/tar.gz/refs/tags/v8.0.2",
        strip = 1,
    },
    dependencies = { "libqhull--qhull" },
    build = function(ctx)
        atomic.check_version_range("qhull-cli", ctx.version, "2020.0", "2020.99")
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        fs.mkdirs(ctx.build_dir)

        local deps = atomic.collect_dep_flags(ctx, {
            lib_filter = function(l) return l == "qhullstatic_r" or l == "qhull_r" end,
        })

        for _, app in ipairs(APPS) do
            local objs = cc.compile {
                sources = { util.join(ctx.src, app.src) },
                includes = deps.includes,
                defines = {},
                flags = { "-O2" },
                cwd = ctx.src,
                outdir = util.join(ctx.build_dir, "obj_" .. app.name),
                compiler = ctx.compiler.wrapper_cc,
                exec = ctx.exec, record = ctx.record, log = ctx.log,
                tag = "qhull-cli",
            }
            cc.link {
                objects = objs,
                output = util.join(bindir, app.name),
                compiler = ctx.compiler.wrapper_cc,
                flags = deps.flat_link_flags,
                cwd = ctx.build_dir,
                exec = ctx.exec, log = ctx.log,
            }
        end

        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
