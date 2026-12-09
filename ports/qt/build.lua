-- qt 6.12.0 -- gcpkg port definition.
-- Qt Base static QtCore; configure uses bundled third-party source trees only.
-- License files are installed under share/doc/qt by gcpkg.r20.
local r20 = require("gcpkg.r20")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local cmake_version = require("gcpkg.cmake_version")
local toolchain = require("gcpkg.toolchain")
local optionsMod = require("gcpkg.options")

return {
    name = "qt",
    version = "6.12.0",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 Base (configurable linkage, modules, and CMake defines from project gcpkg.yaml)",
    source = {
        url = "https://codeload.github.com/qt/qtbase/tar.gz/refs/tags/v6.12.0",
        sha256 = "dff6570582c272cbe744d2e460700318262af505460f4215276459970ae31b46",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        r20.clean_build(ctx)
        r20.restrict_pkgconfig(ctx)
        local opt = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local isShared = (linkage == "shared")
        local bt = ctx.build_type and ctx.build_type() or "Release"
        local isDebug = tostring(bt):lower() == "debug"
        local gen = opt.generator or "Ninja"

        local qtFlags = {
            "-prefix", ctx.prefix,
            isDebug and "-debug" or "-release",
            isShared and "-shared" or "-static",
            "-cmake-generator", gen,
        }
        qtFlags = ctx.all_args(qtFlags)

        local cmakeDefines = {
            CMAKE_EXPORT_COMPILE_COMMANDS = "ON",
            CMAKE_BUILD_TYPE = bt,
            CMAKE_POSITION_INDEPENDENT_CODE = (opt.pic == false) and "OFF" or "ON",
            CMAKE_INSTALL_LIBDIR = "lib",
            BUILD_SHARED_LIBS = isShared and "ON" or "OFF",
            CMAKE_C_COMPILER = ctx.compiler.wrapper_cc,
            CMAKE_CXX_COMPILER = ctx.compiler.wrapper_cxx,
        }
        for k, v in pairs(mo.defines or {}) do cmakeDefines[tostring(k)] = tostring(v) end
        for _, k in ipairs(opt.remove_defines or {}) do cmakeDefines[tostring(k)] = nil end
        for k, v in pairs(opt.defines or {}) do
            if v == false or v == "__unset__" then cmakeDefines[tostring(k)] = nil
            else cmakeDefines[tostring(k)] = tostring(v) end
        end

        local args = util.concat({ util.join(ctx.src, "configure") }, qtFlags, { "--" })
        for _, k in ipairs(util.keys(cmakeDefines)) do
            args[#args + 1] = "-D" .. k .. "=" .. tostring(cmakeDefines[k])
        end
        local policy = cmake_version.policy_arg()
        if policy then args[#args + 1] = policy end
        for _, a in ipairs(toolchain.cmake_args({ chainload = {}, compiler_from_env = true })) do
            args[#args + 1] = a
        end
        ctx.exec(args, { cwd = ctx.build_dir, log = ctx.log })
        ctx.exec({ "cmake", "--build", ctx.build_dir,
                   "--parallel", tostring(ctx.jobs or 2), "--config", bt },
                 { cwd = ctx.src, log = ctx.log })
        ctx.exec({ "cmake", "--install", ctx.build_dir,
                   "--prefix", ctx.prefix, "--config", bt },
                 { cwd = ctx.src, log = ctx.log })
        if opt.skip_post_install ~= true then
            r20.license(ctx, { "LICENSES" })
        end

        local includes = { util.join(ctx.prefix, "include") }
        local libs = {}
        local libdir = util.join(ctx.prefix, "lib")
        for _, mod in ipairs({ "QtCore", "QtGui", "QtWidgets", "QtNetwork", "QtSql",
                               "QtXml", "QtConcurrent", "QtTest", "QtDBus", "QtOpenGL" }) do
            local incp = util.join(ctx.prefix, "include", mod)
            if fs.isdir(incp) then includes[#includes + 1] = incp end
            local libName = mod:gsub("^Qt", "Qt6")
            if fs.isfile(util.join(libdir, "lib" .. libName .. ".a")) or
               fs.isfile(util.join(libdir, "lib" .. libName .. ".so")) then
                libs[#libs + 1] = libName
            end
        end
        if #libs == 0 then libs = { "Qt6Core" } end
        local binaries = {}
        local b = util.join(ctx.prefix, "bin")
        if fs.isdir(b) then binaries[#binaries + 1] = b end
        return {
            includes = includes,
            libdirs = { libdir },
            libs = libs,
            binaries = binaries,
            link_flags = { "-lpthread", "-ldl", "-lz", "-lpcre2-8" },
            compdb_files = { util.join(ctx.build_dir, "compile_commands.json") },
        }
    end,
}
