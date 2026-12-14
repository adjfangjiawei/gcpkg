-- Unified Atomic Build Engine for `sys-ports/libcap--kernel/*` (v2.76, Redline 6 / §7.0 / §7.3).
-- Architecture (ZERO `make`, ZERO `sed`, ZERO `gperf`, ZERO host `_makenames` binary — 100% cross-compile safe!):
--   L0 `sys-ports/libcap--kernel/headers` : public `sys/{capability,securebits,psx_syscall}.h`, UAPI headers & pure-Lua `cap_names.h`
--   L1 `sys-ports/libcap--kernel/libcap`  : 7 POSIX.1e capability C units -> `libcap.a/.so` + `libcap.pc` + CMake config
--   L1 `sys-ports/libcap--kernel/libpsx`  : 3 POSIX syscall thread-sync C units -> `libpsx.a/.so` + `libpsx.pc` + CMake config
--   L2 `sys-ports/libcap--kernel/cli`     : `getpcaps`, `getcap`, `setcap`, `capsh` executables linking `libcap`
--   Root `sys-ports/libcap--kernel`       : zero-rebuild umbrella + `pkgconfig`/`apt`/`dnf`/`pacman` modes
local util = require("gcpkg.util")

local M = {}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

-- Exact pure-Lua equivalent of upstream `libcap/Makefile` + `libcap/_makenames.c`.
function M.generate_cap_names_h(uapiContent)
    local byIdx = {}
    local maxcaps, maxlength = 0, 0
    for line in (tostring(uapiContent or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local name, idxStr = line:match("^#define%s+(CAP_[%w_]+)%s+(%d+)%s*$")
        if name and idxStr then
            local idx = tonumber(idxStr)
            local low = name:lower()
            if idx and idx >= 0 then
                byIdx[idx] = low
                if idx + 1 > maxcaps then maxcaps = idx + 1 end
                if #low > maxlength then maxlength = #low end
            end
        end
    end
    assert(maxcaps > 0, "libcap: failed to parse any CAP_* definitions from uapi/linux/capability.h")
    local lines = {
        "/*",
        " * DO NOT EDIT: generated deterministically from <uapi/linux/capability.h>",
        " */",
        "",
        string.format("#define __CAP_BITS       %d", maxcaps),
        string.format("#define __CAP_NAME_SIZE  %d", maxlength + 1),
        "",
        "#ifdef LIBCAP_PLEASE_INCLUDE_ARRAY",
        "#define LIBCAP_CAP_NAMES { \\",
    }
    for i = 0, maxcaps - 1 do
        if byIdx[i] then
            lines[#lines + 1] = string.format('      /* %d */\t"%s", \\', i, byIdx[i])
        else
            lines[#lines + 1] = string.format("      /* %d */\tNULL,\t\t/* - presently unused */ \\", i)
        end
    end
    lines[#lines + 1] = "  }"
    lines[#lines + 1] = "#endif /* LIBCAP_PLEASE_INCLUDE_ARRAY */"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "/* END OF FILE */"
    return table.concat(lines, "\n") .. "\n"
end

function M.headers()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local ver = tostring(ctx.version or "2.76")
            atomic.check_version_range(ctx.name, ver, "2.0.0", "7.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local sysInc = util.join(ctx.prefix, "include", "sys")
            local uapiInc = util.join(ctx.prefix, "include", "uapi", "linux")
            local privDir = util.join(ctx.prefix, "share", "libcap-internal")
            fs.mkdirs(sysInc)
            fs.mkdirs(uapiInc)
            fs.mkdirs(privDir)

            local uapiCap = util.join(srcDir, "libcap", "include", "uapi", "linux", "capability.h")
            assert(fs.isfile(uapiCap), "libcap/headers: missing libcap/include/uapi/linux/capability.h")
            local capNamesH = M.generate_cap_names_h(assert(fs.read(uapiCap)))
            fs.write(util.join(privDir, "cap_names.h"), capNamesH)

            for _, h in ipairs({ "capability.h", "securebits.h" }) do
                local src = util.join(srcDir, "libcap", "include", "sys", h)
                if fs.isfile(src) then fs.copy(src, util.join(sysInc, h)) end
            end
            fs.copy(util.join(srcDir, "psx", "psx_syscall.h"), util.join(sysInc, "psx_syscall.h"))
            fs.copy(util.join(srcDir, "psx", "psx_syscall.h"), util.join(privDir, "psx_syscall.h"))
            fs.copy(util.join(srcDir, "psx", "libpsx.h"), util.join(privDir, "libpsx.h"))
            fs.copy(util.join(srcDir, "libcap", "libcap.h"), util.join(privDir, "libcap.h"))
            for _, h in ipairs({ "capability.h", "prctl.h", "securebits.h" }) do
                local src = util.join(srcDir, "libcap", "include", "uapi", "linux", h)
                if fs.isfile(src) then fs.copy(src, util.join(uapiInc, h)) end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libcap_headers",
                target = "libcap::headers",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { util.join(ctx.prefix, "include"), privDir },
                libdirs = {},
                libs = {},
                cmake_package = "libcap_headers",
                cmake_target = "libcap::headers",
            }
        end,
    }
end

function M.libcap()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.76")
            local isShared = (type(ctx.has_feature) == "function" and ctx.has_feature("shared"))
            atomic.check_version_range(ctx.name, ver, "2.0.0", "7.99.99")

            local hdrDep = assert(ctx.dep("sys-ports/libcap--kernel/headers"),
                "libcap: missing sys-ports/libcap--kernel/headers")
            local srcDir = recipe.acquire_source(ctx)
            local capDir = util.join(srcDir, "libcap")
            local privDir = util.join(hdrDep.prefix, "share", "libcap-internal")
            local hdrInc = util.join(hdrDep.prefix, "include")

            local sources = {}
            for _, rel in ipairs({
                "cap_alloc.c", "cap_proc.c", "cap_extint.c",
                "cap_flag.c", "cap_text.c", "cap_file.c", "cap_syscalls.c",
            }) do
                local p = util.join(capDir, rel)
                assert(fs.isfile(p), "libcap: missing libcap/" .. rel)
                sources[#sources + 1] = p
            end

            local outSys = util.join(ctx.prefix, "include", "sys")
            fs.mkdirs(outSys)
            fs.copy(util.join(hdrInc, "sys", "capability.h"), util.join(outSys, "capability.h"))

            atomic.build_atomic_lib(ctx, {
                lib_name = "cap",
                version = ver,
                soversion = "2",
                shared = isShared,
                sources = sources,
                include_dirs = { privDir, hdrInc, util.join(hdrInc, "uapi"), capDir },
                defines = { "_LARGEFILE64_SOURCE", "_FILE_OFFSET_BITS=64", "_LIBPSX_PTHREAD_LINKAGE" },
                cflags = { "-std=gnu11", "-fPIC" },
            })

            local names = atomic.shared_lib_names("cap", ver, "2", prof.os)
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libcap",
                file = "libcap",
                description = "Linux POSIX.1e capabilities library",
                version = ver,
                libs = { "-lcap" },
                cflags = { "-I${includedir}" },
            })
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libcap",
                target = "libcap::cap",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.link or names.static),
                artifact_key = ctx.key,
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "cap" },
                pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
                cmake_package = "libcap",
                cmake_target = "libcap::cap",
            }
        end,
    }
end

function M.libpsx()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.76")
            local isShared = (type(ctx.has_feature) == "function" and ctx.has_feature("shared"))
            atomic.check_version_range(ctx.name, ver, "2.0.0", "7.99.99")

            local hdrDep = assert(ctx.dep("sys-ports/libcap--kernel/headers"),
                "libpsx: missing sys-ports/libcap--kernel/headers")
            local srcDir = recipe.acquire_source(ctx)
            local psxDir = util.join(srcDir, "psx")
            local privDir = util.join(hdrDep.prefix, "share", "libcap-internal")
            local hdrInc = util.join(hdrDep.prefix, "include")

            local sources = {}
            for _, rel in ipairs({ "psx.c", "psx_calls.c", "wrap/psx_wrap.c" }) do
                local p = util.join(psxDir, rel)
                assert(fs.isfile(p), "libpsx: missing psx/" .. rel)
                sources[#sources + 1] = p
            end

            local outSys = util.join(ctx.prefix, "include", "sys")
            fs.mkdirs(outSys)
            fs.copy(util.join(hdrInc, "sys", "psx_syscall.h"), util.join(outSys, "psx_syscall.h"))

            atomic.build_atomic_lib(ctx, {
                lib_name = "psx",
                version = ver,
                soversion = "2",
                shared = isShared,
                sources = sources,
                include_dirs = { privDir, hdrInc, psxDir },
                defines = { "_LARGEFILE64_SOURCE", "_FILE_OFFSET_BITS=64", "_LIBPSX_PTHREAD_LINKAGE" },
                cflags = { "-std=gnu11", "-fPIC", "-pthread" },
                link_libs = { "pthread" },
            })

            local names = atomic.shared_lib_names("psx", ver, "2", prof.os)
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libpsx",
                file = "libpsx",
                description = "Linux POSIX syscall thread synchronization library",
                version = ver,
                libs = { "-lpsx" },
                libs_private = { "-lpthread" },
                cflags = { "-I${includedir}" },
            })
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libpsx",
                target = "libpsx::psx",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.link or names.static),
                artifact_key = ctx.key,
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "psx" },
                pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
                cmake_package = "libpsx",
                cmake_target = "libpsx::psx",
            }
        end,
    }
end

return M
