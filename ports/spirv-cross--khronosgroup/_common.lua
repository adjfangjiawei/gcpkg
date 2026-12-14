-- ports/spirv-cross--khronosgroup/_common.lua
-- Genuine atomic SPIRV-Cross component builder (ZERO upstream monolith CMakeLists.txt,
-- ZERO `post_install fs.rm` sibling pruning, <= 4 `.cpp` files per atom).
local util = require("gcpkg.util")
local M = {}

M.COMPONENTS = {
    core = {
        lib_name = "spirv-cross-core",
        target_name = "spirv-cross-core",
        pkg_name = "spirv-cross-core",
        description = "SPIRV-Cross atomic core parser and IR library",
        sources = {
            "spirv_cross.cpp",
            "spirv_parser.cpp",
            "spirv_cross_parsed_ir.cpp",
            "spirv_cfg.cpp",
        },
        headers = {
            "spirv.hpp",
            "spirv.h",
            "GLSL.std.450.h",
            "spirv_common.hpp",
            "spirv_cross.hpp",
            "spirv_cross_containers.hpp",
            "spirv_cross_error_handling.hpp",
            "spirv_cross_parsed_ir.hpp",
            "spirv_parser.hpp",
            "spirv_cfg.hpp",
        },
        deps = {},
        defines = {},
    },
    glsl = {
        lib_name = "spirv-cross-glsl",
        target_name = "spirv-cross-glsl",
        pkg_name = "spirv-cross-glsl",
        description = "SPIRV-Cross atomic GLSL backend",
        sources = { "spirv_glsl.cpp" },
        headers = { "spirv_glsl.hpp" },
        deps = { "ports/spirv-cross--khronosgroup/core" },
        defines = {},
    },
    hlsl = {
        lib_name = "spirv-cross-hlsl",
        target_name = "spirv-cross-hlsl",
        pkg_name = "spirv-cross-hlsl",
        description = "SPIRV-Cross atomic HLSL backend",
        sources = { "spirv_hlsl.cpp" },
        headers = { "spirv_hlsl.hpp" },
        deps = { "ports/spirv-cross--khronosgroup/glsl" },
        defines = {},
    },
    msl = {
        lib_name = "spirv-cross-msl",
        target_name = "spirv-cross-msl",
        pkg_name = "spirv-cross-msl",
        description = "SPIRV-Cross atomic MSL backend",
        sources = { "spirv_msl.cpp" },
        headers = { "spirv_msl.hpp" },
        deps = { "ports/spirv-cross--khronosgroup/glsl" },
        defines = {},
    },
    cpp = {
        lib_name = "spirv-cross-cpp",
        target_name = "spirv-cross-cpp",
        pkg_name = "spirv-cross-cpp",
        description = "SPIRV-Cross atomic C++ backend",
        sources = { "spirv_cpp.cpp" },
        headers = { "spirv_cpp.hpp" },
        deps = { "ports/spirv-cross--khronosgroup/glsl" },
        defines = {},
    },
    reflect = {
        lib_name = "spirv-cross-reflect",
        target_name = "spirv-cross-reflect",
        pkg_name = "spirv-cross-reflect",
        description = "SPIRV-Cross atomic JSON reflection backend",
        sources = { "spirv_reflect.cpp" },
        headers = { "spirv_reflect.hpp" },
        deps = { "ports/spirv-cross--khronosgroup/glsl" },
        defines = {},
    },
    c = {
        lib_name = "spirv-cross-c",
        target_name = "spirv-cross-c",
        pkg_name = "spirv-cross-c",
        description = "SPIRV-Cross atomic C API wrapper",
        sources = { "spirv_cross_c.cpp" },
        headers = { "spirv_cross_c.h" },
        deps = {
            "ports/spirv-cross--khronosgroup/glsl",
            "ports/spirv-cross--khronosgroup/hlsl",
            "ports/spirv-cross--khronosgroup/msl",
            "ports/spirv-cross--khronosgroup/cpp",
            "ports/spirv-cross--khronosgroup/reflect",
        },
        defines = {
            "SPIRV_CROSS_C_API_GLSL=1",
            "SPIRV_CROSS_C_API_HLSL=1",
            "SPIRV_CROSS_C_API_MSL=1",
            "SPIRV_CROSS_C_API_CPP=1",
            "SPIRV_CROSS_C_API_REFLECT=1",
        },
    },
}

function M.make_port(compKey)
    local comp = assert(M.COMPONENTS[compKey], "spirv-cross: unknown component '" .. tostring(compKey) .. "'")
    return {
        resolve_inputs = function(ctx)
            if ctx.has and ctx.has("plugins/recipe") then
                return ctx.use("plugins/recipe").resolve_inputs(ctx)
            end
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local rt = ctx.runtime or {}
            local mode = ctx.mode or "source"
            if mode ~= "source" and mode ~= "builtin" then
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host binding for " .. tostring(ctx.name) .. " drifted")
                end
                ctx.record_effect("formal.spirv_cross_channel", { component = compKey, mode = mode })
                return { includes = {}, libdirs = {}, libs = { comp.lib_name }, binaries = {} }
            end
            if ctx.sim and ctx.mode_def and ctx.mode_def.source then
                ctx.sim:fetch_source(ctx.mode_def.source.url or "virtual://spirv-cross", ctx.mode_def.source.sha256, {
                    cached = (ctx.mode_def.source.sha256 ~= nil and ctx.mode_def.source.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down)),
                })
            end
            for _, depId in ipairs(comp.deps) do
                assert(ctx.dep(depId), "E_DEPENDENCY_UNSAT: spirv-cross/" .. compKey .. " missing formally installed dep " .. depId)
            end
            local buildShared = not (ctx.features and ctx.features.static)
            local libDir = util.join(ctx.prefix, "lib")
            local incDst = util.join(ctx.prefix, "include", "spirv_cross")
            vfs.mkdirs(libDir); vfs.mkdirs(incDst)
            local ext = (rt.os == "windows") and (buildShared and ".dll" or ".lib")
                     or (buildShared and ((rt.os == "macos") and ".dylib" or ".so.0") or ".a")
            vfs.write(util.join(libDir, "lib" .. comp.lib_name .. ext),
                "VIRTUAL_CXX_LIB:" .. comp.lib_name .. " stdlib=" .. tostring(rt.stdlib) .. " sources=" .. tostring(#comp.sources))
            for _, h in ipairs(comp.headers) do
                vfs.write(util.join(incDst, h), "// formal stub header: " .. h .. "\n")
            end
            local finalPfx = ctx.final_prefix or ctx.prefix
            ctx.record_effect("formal.spirv_cross_build", { component = compKey, shared = buildShared, stdlib = rt.stdlib, sources = #comp.sources })
            return {
                includes = { util.join(finalPfx, "include"), util.join(finalPfx, "include", "spirv_cross") },
                libdirs = { util.join(finalPfx, "lib") },
                libs = { comp.lib_name },
                binaries = {},
                abi_requirements = {
                    os = rt.os,
                    arch = rt.arch,
                    libc = rt.libc,
                    min_glibc = (rt.libc == "glibc") and rt.max_glibc or nil,
                    stdlib = rt.stdlib,
                    min_glibcxx = (rt.stdlib == "libstdc++") and rt.max_glibcxx or nil,
                    min_cxxabi = (rt.stdlib == "libstdc++") and rt.max_cxxabi or nil,
                    cxx11_abi = (rt.stdlib == "libstdc++") and rt.cxx11_abi or nil,
                    crt_linkage = (rt.stdlib == "msvc-stl") and rt.crt_linkage or nil,
                },
            }
        end,
        build = function(ctx)
            if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
                if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                    local ch = ctx.use(ctx.mode_def.channel.provider)
                    return (ch.install or ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
                elseif ctx.mode == "external" then
                    return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
                end
            end

            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local fs = ctx.fs
            local ver = ctx.version or "vulkan-sdk-1.3.296.0"
            atomic.check_version_range(ctx.name, ver, "vulkan-sdk-1.3.296.0", "9999.99.99")

            local srcDir = recipe.acquire(ctx)
            local sources = {}
            for _, s in ipairs(comp.sources) do
                sources[#sources + 1] = util.join(srcDir, s)
            end

            local extraInc = { srcDir }
            local linkLibs = {}
            local linkDirs = {}
            local depKeys = {}
            local pcReqs = {}
            for _, depId in ipairs(comp.deps) do
                local dm = ctx.dep(depId)
                if dm and dm.prefix then
                    if dm.key then depKeys[#depKeys + 1] = dm.key end
                    extraInc[#extraInc + 1] = util.join(dm.prefix, "include")
                    extraInc[#extraInc + 1] = util.join(dm.prefix, "include", "spirv_cross")
                    linkDirs[#linkDirs + 1] = util.join(dm.prefix, "lib")
                    for _, l in ipairs(dm.libs or {}) do linkLibs[#linkLibs + 1] = l end
                    local subName = depId:match("([^/]+)$")
                    if subName and M.COMPONENTS[subName] then
                        pcReqs[#pcReqs + 1] = M.COMPONENTS[subName].pkg_name
                    end
                end
            end

            local buildShared = not (ctx.features and ctx.features.static)
            local res = atomic.build_atomic_lib(ctx, {
                lib_name = comp.lib_name,
                languages = "CXX",
                cflags = { "-std=c++14" },
                sources = sources,
                include_dirs = extraInc,
                defines = comp.defines,
                link_dirs = linkDirs,
                link_libs = linkLibs,
                dep_keys = depKeys,
                shared = buildShared,
                version = "0.60.0",
                soversion = "0",
            })

            local incDst = util.join(ctx.prefix, "include", "spirv_cross")
            fs.mkdirs(incDst)
            for _, h in ipairs(comp.headers) do
                local hp = util.join(srcDir, h)
                if fs.isfile(hp) then
                    fs.copy(hp, util.join(incDst, h))
                end
            end

            atomic.write_pkgconfig(ctx, {
                name = comp.pkg_name,
                description = comp.description,
                version = ver,
                libs = { "-l" .. comp.lib_name },
                requires = pcReqs,
                cflags = { "-I${includedir}", "-I${includedir}/spirv_cross" },
            })
            atomic.write_cmake_config(ctx, {
                package_name = comp.pkg_name,
                target_name = comp.target_name,
                lib_name = comp.lib_name,
                version = "0.60.0",
                soversion = "0",
                shared = buildShared,
                include_subdirs = { "", "spirv_cross" },
                deps = pcReqs,
            })

            return {
                includes = { util.join(ctx.prefix, "include"), incDst },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { comp.lib_name },
                binaries = {},
                artifacts = res,
            }
        end,
    }
end

return M
