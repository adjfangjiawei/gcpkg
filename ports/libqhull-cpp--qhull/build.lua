-- libqhull-cpp 2020.2 -- atomic Qhull C++ interface library linking libqhull.
-- Compatible upstream range: Qhull 2020.x / v8.x (src/libqhullcpp/*.cpp dynamic discovery).
local atomic = require("gcpkg.atomic")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

return {
    name = "libqhull-cpp--qhull",
    version = "2020.2",
    license = "Qhull",
    homepage = "http://www.qhull.org",
    description = "Atomic Qhull C++ wrapper static library (libqhullcpp, depends on libqhull)",
    source = {
        url = "https://codeload.github.com/qhull/qhull/tar.gz/refs/tags/v8.0.2",
        strip = 1,
    },
    dependencies = { "libqhull--qhull" },
    build = function(ctx)
        atomic.check_version_range("libqhull-cpp", ctx.version, "2020.0", "2020.99")
        local v = atomic.detect_version(ctx.src, "8.0.2", {
            cmake_patterns = { 'set%(qhull_VERSION2%s+"([%d%.]+)"%)', 'set%(qhull_VERSION%s+([%d%.]+)%)' },
        })
        local libdir = util.join(ctx.prefix, "lib")
        local incdir = util.join(ctx.prefix, "include", "libqhullcpp")
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        fs.mkdirs(ctx.build_dir)

        local deps = atomic.collect_dep_flags(ctx)
        local incs = util.concat({ util.join(ctx.src, "src") }, deps.includes)
        local srcDir = util.join(ctx.src, "src", "libqhullcpp")
        local srcs = atomic.collect_files(srcDir, { "%.cpp$" }, { "^qt%-", "%-cpp%.cpp$" })

        local objs = cc.compile {
            sources = srcs,
            includes = incs,
            defines = {},
            flags = { "-O2", "-fPIC" },
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cxx,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "libqhull-cpp",
        }

        local outLib = util.join(libdir, "libqhullcpp.a")
        local arCmd = { ctx.compiler.ar or "ar", "rcs", outLib }
        for _, o in ipairs(objs) do arCmd[#arCmd + 1] = o end
        ctx.exec(arCmd, { cwd = ctx.build_dir, log = ctx.log })

        for _, h in ipairs(atomic.collect_files(srcDir, { "%.h$" })) do
            ctx.exec({ "cp", "-f", h, util.join(incdir, util.basename(h)) }, { log = ctx.log })
        end
        local roadTest = util.join(ctx.src, "src", "qhulltest", "RoadTest.h")
        if fs.isfile(roadTest) then
            ctx.exec({ "cp", "-f", roadTest, util.join(incdir, "RoadTest.h") }, { log = ctx.log })
        end

        atomic.write_pkgconfig {
            prefix = ctx.prefix,
            name = "qhullcpp",
            description = "Qhull C++ interface static library",
            version = v.version,
            libs = { "qhullcpp" },
        }

        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "qhullcpp" },
            binaries = {},
        }
    end,
}
