-- Unified Ultra-Fine Atomic Build Engine for `sys-ports/libusb/*` (v1.0.30, Redline 6 / §7.0 / §7.3).
-- Architecture (ZERO `autoreconf`, ZERO `./configure`, ZERO Autotools!):
--   L0 `sys-ports/libusb/config`     : pure-platform `config.h`, public `libusb-1.0/libusb.h` & private headers
--   L1 `sys-ports/libusb/core`       : `core.c`, `descriptor.c`, `hotplug.c`, `strerror.c`
--   L1 `sys-ports/libusb/io`         : `io.c`, `sync.c`
--   L1 `sys-ports/libusb/os-backend` : OS-specific USB transport, threading & event backend
--   L2 `sys-ports/libusb/libusb-1.0` : static/shared `libusb-1.0` library + `libusb-1.0.pc` + CMake config
--   Root `sys-ports/libusb`          : zero-rebuild source umbrella + `apt`/`dnf`/`brew`/`pacman`/`pkgconfig` modes
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function libusb_cflags(prof)
    if prof.compiler == "msvc" then
        return { "/std:c11" }
    end
    local flags = { "-std=gnu11", "-fvisibility=hidden" }
    if prof.os ~= "windows" then
        flags[#flags + 1] = "-pthread"
    end
    return flags
end

local function os_backend_sources(fs, libDir, prof)
    local rels = {}
    if prof.os == "windows" then
        rels = {
            "os/events_windows.c",
            "os/threads_windows.c",
            "os/windows_common.c",
            "os/windows_usbdk.c",
            "os/windows_winusb.c",
        }
    elseif prof.os == "linux" then
        rels = {
            "os/events_posix.c",
            "os/threads_posix.c",
            "os/linux_usbfs.c",
            "os/linux_netlink.c",
        }
    elseif prof.os == "macos" or prof.os == "darwin" then
        rels = {
            "os/events_posix.c",
            "os/threads_posix.c",
            "os/darwin_usb.c",
        }
    elseif prof.os == "openbsd" then
        rels = { "os/events_posix.c", "os/threads_posix.c", "os/openbsd_usb.c" }
    elseif prof.os == "netbsd" then
        rels = { "os/events_posix.c", "os/threads_posix.c", "os/netbsd_usb.c" }
    else
        rels = { "os/events_posix.c", "os/threads_posix.c", "os/null_usb.c" }
    end
    local out = {}
    for _, rel in ipairs(rels) do
        local p = util.join(libDir, rel)
        assert(fs.isfile(p), "libusb/os-backend: missing libusb/" .. rel)
        out[#out + 1] = p
    end
    return out
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.0.30")
            atomic.check_version_range(ctx.name, ver, "1.0.0", "6.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local libDir = util.join(srcDir, "libusb")
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)

            local pubInc = util.join(ctx.prefix, "include", "libusb-1.0")
            local privDir = util.join(ctx.prefix, "share", "libusb-internal")
            local osHdrDir = util.join(privDir, "os")
            fs.mkdirs(pubInc)
            fs.mkdirs(osHdrDir)

            local cfgPath = util.join(privDir, "config.h")
            atomic.render_config_h({ output = cfgPath, macros = macros, guard = "GCPKG_LIBUSB_CONFIG_H" })
            local visibilityBlock = (prof.compiler == "msvc") and [[
#ifndef DEFAULT_VISIBILITY
#define DEFAULT_VISIBILITY
#endif
#ifndef PRINTF_FORMAT
#define PRINTF_FORMAT(a, b)
#endif
]] or [[
#ifndef DEFAULT_VISIBILITY
#define DEFAULT_VISIBILITY __attribute__((visibility("default")))
#endif
#ifndef PRINTF_FORMAT
#define PRINTF_FORMAT(a, b) __attribute__((__format__(__printf__, a, b)))
#endif
]]
            fs.write(cfgPath, (fs.read(cfgPath) or "") .. "\n" .. visibilityBlock)

            fs.copy(util.join(libDir, "libusb.h"), util.join(pubInc, "libusb.h"))
            for _, h in ipairs({ "libusb.h", "libusbi.h", "version.h", "version_nano.h" }) do
                local p = util.join(libDir, h)
                if fs.isfile(p) then fs.copy(p, util.join(privDir, h)) end
            end
            for _, rel in ipairs(fs.walk_files(util.join(libDir, "os")) or {}) do
                local norm = rel:gsub("\\", "/")
                if norm:match("%.h$") then
                    local dst = util.join(osHdrDir, norm)
                    fs.mkdirs(util.dirname(dst))
                    fs.copy(util.join(libDir, "os", norm), dst)
                end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libusb_config",
                target = "libusb::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { util.join(ctx.prefix, "include"), pubInc, privDir },
                libdirs = {},
                libs = {},
                cmake_package = "libusb_config",
                cmake_target = "libusb::config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "libusb/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.0.30")
            atomic.check_version_range(ctx.name, ver, "1.0.0", "6.99.99")

            local cfgDep = assert(ctx.dep("sys-ports/libusb/config"), "missing sys-ports/libusb/config")
            local srcDir = recipe.acquire_source(ctx)
            local libDir = util.join(srcDir, "libusb")
            local privDir = util.join(cfgDep.prefix, "share", "libusb-internal")

            local sources = {}
            if spec.atom_name == "os-backend" then
                sources = os_backend_sources(fs, libDir, prof)
            else
                for _, rel in ipairs(spec.sources or {}) do
                    local p = util.join(libDir, rel)
                    assert(fs.isfile(p), "libusb/" .. spec.atom_name .. ": missing libusb/" .. rel)
                    sources[#sources + 1] = p
                end
            end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "os"), libDir },
                defines = { "HAVE_CONFIG_H" },
                cflags = libusb_cflags(prof),
            })
            local names = atomic.shared_lib_names(spec.lib_name, ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { util.join(cfgDep.prefix, "include"), util.join(cfgDep.prefix, "include", "libusb-1.0") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
            }
        end,
    }
end

function M.libusb()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.0.30")
            local isShared = (type(ctx.has_feature) == "function" and ctx.has_feature("shared"))

            local cfgDep = assert(ctx.dep("sys-ports/libusb/config"), "missing sys-ports/libusb/config")
            local coreDep = assert(ctx.dep("sys-ports/libusb/core"), "missing sys-ports/libusb/core")
            local ioDep = assert(ctx.dep("sys-ports/libusb/io"), "missing sys-ports/libusb/io")
            local osDep = assert(ctx.dep("sys-ports/libusb/os-backend"), "missing sys-ports/libusb/os-backend")

            local archives = {
                assert(atomic.find_dep_lib(coreDep, { "usb_core" }, { static_only = true }), "missing usb_core archive"),
                assert(atomic.find_dep_lib(ioDep,   { "usb_io" },   { static_only = true }), "missing usb_io archive"),
                assert(atomic.find_dep_lib(osDep,   { "usb_os" },   { static_only = true }), "missing usb_os archive"),
            }
            local sysLibs = {}
            local pcPriv = {}
            if prof.os == "linux" then
                sysLibs = { "pthread" }
                pcPriv = { "-lpthread" }
            elseif prof.os == "macos" or prof.os == "darwin" then
                sysLibs = { "objc", "-framework IOKit", "-framework CoreFoundation", "-framework Security" }
                pcPriv = { "-lobjc", "-Wl,-framework,IOKit", "-Wl,-framework,CoreFoundation", "-Wl,-framework,Security" }
            elseif prof.os == "windows" then
                sysLibs = { "setupapi", "ole32", "advapi32" }
                pcPriv = { "-lsetupapi", "-lole32", "-ladvapi32" }
            else
                sysLibs = { "pthread" }
                pcPriv = { "-lpthread" }
            end

            local pubInc = util.join(ctx.prefix, "include", "libusb-1.0")
            fs.mkdirs(pubInc)
            fs.copy(util.join(cfgDep.prefix, "include", "libusb-1.0", "libusb.h"), util.join(pubInc, "libusb.h"))

            atomic.assemble_library(ctx, {
                lib_name = "usb-1.0",
                version = ver,
                soversion = "0",
                shared = isShared,
                atom_archives = archives,
                link_libs = sysLibs,
                dep_keys = {},
            })

            local names = atomic.shared_lib_names("usb-1.0", ver, "0", prof.os)
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libusb-1.0",
                file = "libusb-1.0",
                description = "C API for USB device access from Linux, macOS, Windows, OpenBSD/NetBSD and Solaris userspace",
                version = ver,
                libs = { "-lusb-1.0" },
                libs_private = pcPriv,
                cflags = { "-I${includedir}/libusb-1.0" },
            })
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libusb-1.0",
                target = "libusb-1.0::usb-1.0",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.link or names.static),
                include_subdirs = { "include", "include/libusb-1.0" },
                artifact_key = ctx.key,
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include"), pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "usb-1.0" },
                pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
                cmake_package = "libusb-1.0",
                cmake_target = "libusb-1.0::usb-1.0",
            }
        end,
    }
end

return M
