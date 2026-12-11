-- quickjs-cli 2025-04-26 -- atomic QuickJS CLI tools (qjs, qjsc) linking libquickjs.
-- Compatible upstream range: QuickJS 2024..2025 releases (qjs.c, qjsc.c, repl.js).
local atomic = require("gcpkg.atomic")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local cc = require("gcpkg.build.cc")

return {
    name = "quickjs--bellard/cli",
    version = "2025-04-26",
    license = "MIT",
    homepage = "https://bellard.org/quickjs/",
    description = "QuickJS CLI interpreter (qjs) and bytecode-to-C compiler (qjsc) linking atomic libquickjs",
    source = {
        url = "https://bellard.org/quickjs/quickjs-2025-04-26.tar.xz",
        strip = 1,
    },
    dependencies = { "quickjs--bellard/libquickjs" },
    build = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        fs.mkdirs(bindir)
        fs.mkdirs(ctx.build_dir)

        local ver = (fs.read(util.join(ctx.src, "VERSION")) or ctx.version):gsub("%s+$", "")
        local deps = atomic.collect_dep_flags(ctx)
        local incs = util.concat({ ctx.src }, deps.includes)
        local qjsPrefix = ctx.prefix
        for _, dep in ipairs(ctx.all_dependencies or {}) do
            if dep.name == "quickjs--bellard/libquickjs" and dep.prefix then qjsPrefix = dep.prefix end
        end

        local commonDefines = { "_GNU_SOURCE", 'CONFIG_VERSION="' .. ver .. '"' }
        local commonFlags = { "-O2", "-fwrapv", "-funsigned-char", "-Wno-sign-compare", "-Wno-unused-parameter" }

        local qjscObjs = cc.compile {
            sources = { util.join(ctx.src, "qjsc.c") },
            includes = incs,
            defines = util.concat(commonDefines, { 'CONFIG_CC="clang"', 'CONFIG_PREFIX="' .. qjsPrefix .. '"' }),
            flags = commonFlags,
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj_qjsc"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "quickjs-cli",
        }
        local qjscExe = util.join(bindir, "qjsc")
        cc.link {
            objects = qjscObjs, output = qjscExe,
            compiler = ctx.compiler.wrapper_cc, flags = deps.flat_link_flags,
            cwd = ctx.build_dir, exec = ctx.exec, log = ctx.log,
        }

        local replC = util.join(ctx.build_dir, "repl.c")
        ctx.exec({ qjscExe, "-s", "-c", "-o", replC, "-m", util.join(ctx.src, "repl.js") },
                 { cwd = ctx.src, log = ctx.log, env = ctx.env })

        local qjsObjs = cc.compile {
            sources = { util.join(ctx.src, "qjs.c"), replC },
            includes = incs,
            defines = commonDefines,
            flags = commonFlags,
            cwd = ctx.src,
            outdir = util.join(ctx.build_dir, "obj_qjs"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            tag = "quickjs-cli",
        }
        cc.link {
            objects = qjsObjs, output = util.join(bindir, "qjs"),
            compiler = ctx.compiler.wrapper_cc, flags = util.concat({ "-rdynamic" }, deps.flat_link_flags),
            cwd = ctx.build_dir, exec = ctx.exec, log = ctx.log,
        }

        return { includes = {}, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
}
