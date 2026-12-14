-- Shared atomic build helper for `ports/brotli--google/*` (common / dec / enc / cli).
local util = require("gcpkg.util")
local M = {}

local function find_dep_lib(fs, dep, libName)
    if not dep then return nil end
    local dirs = {}
    for _, d in ipairs(dep.libdirs or {}) do dirs[#dirs + 1] = d end
    if dep.prefix then
        dirs[#dirs + 1] = util.join(dep.prefix, "lib")
        dirs[#dirs + 1] = util.join(dep.prefix, "lib64")
    end
    local exts = (dep.linkage == "shared" or dep.scope == "system")
        and { ".so", ".dylib", ".a", ".lib" }
        or  { ".a", ".lib", ".so", ".dylib" }
    for _, d in ipairs(dirs) do
        for _, ext in ipairs(exts) do
            local p1 = util.join(d, "lib" .. libName .. ext)
            if fs.isfile(p1) or fs.is_symlink(p1) then return p1 end
            local p2 = util.join(d, libName .. ext)
            if fs.isfile(p2) or fs.is_symlink(p2) then return p2 end
        end
    end
    return nil
end

function M.resolve_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    if ctx.has and ctx.has("plugins/acquire/source-acquire") then
        return ctx.use("plugins/acquire/source-acquire").resolve_inputs(ctx)
    end
    return nil
end

function M.build_lib(ctx, spec)
    if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
        local ch = ctx.use(ctx.mode_def.channel.provider)
        return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
    end

    local recipe = ctx.use("plugins/recipe")
    local atomic = recipe.atomic
    local isShared = (ctx.active_features and ctx.active_features.shared == true)
    local ver = tostring(ctx.version or "1.1.0")
    local sover = "1"
    local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"

    local comDep = spec.needs_common and assert(ctx.dep("ports/brotli--google/common"), "missing ports/brotli--google/common") or nil
    local depKeys = (comDep and comDep.key and comDep.scope ~= "system") and { comDep.key } or {}
    local rpaths = table.concat(atomic.rpath_for_deps({ os = targetOs }, depKeys), ";")

    local libName = spec.lib_name
    local srcGlob = spec.src_glob
    local headers = spec.headers or {}
    local cmSrc = util.join(ctx.build_dir, "cm_src")

    local def = recipe.define {
        kind = "cmake",
        pre_build = function(c)
            local srcEsc = tostring(c.src):gsub("\\", "/")
            local lines = {
                "cmake_minimum_required(VERSION 3.16)",
                string.format("project(%s VERSION %s LANGUAGES C)", libName, ver),
                'option(BUILD_SHARED_LIBS "Build shared library" OFF)',
                "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
                string.format('set(CMAKE_INSTALL_RPATH "%s")', rpaths),
                "set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)",
                string.format('set(BROTLI_SRC "%s")', srcEsc),
                string.format('file(GLOB SRCS "${BROTLI_SRC}/%s")', srcGlob),
                string.format("add_library(%s ${SRCS})", libName),
                string.format("target_include_directories(%s PUBLIC", libName),
                '  "$<BUILD_INTERFACE:${BROTLI_SRC}/c/include>"',
                '  "$<INSTALL_INTERFACE:include>"',
                ")",
            }
            if comDep then
                local comIncs = (type(comDep.includes) == "table" and #comDep.includes > 0)
                    and comDep.includes or { util.join(comDep.prefix, "include") }
                local comLibs = (type(comDep.libdirs) == "table" and #comDep.libdirs > 0)
                    and comDep.libdirs or { util.join(comDep.prefix, "lib") }
                for _, d in ipairs(comIncs) do
                    lines[#lines + 1] = string.format('target_include_directories(%s PRIVATE "%s")', libName, tostring(d):gsub("\\", "/"))
                end
                for _, d in ipairs(comLibs) do
                    lines[#lines + 1] = string.format('target_link_directories(%s PRIVATE "%s")', libName, tostring(d):gsub("\\", "/"))
                end
                local exactCom = find_dep_lib(c.fs, comDep, "brotlicommon")
                local linkTok = exactCom and ('"' .. exactCom:gsub("\\", "/") .. '"') or "brotlicommon"
                lines[#lines + 1] = string.format("target_link_libraries(%s PRIVATE %s)", libName, linkTok)
            end
            if targetOs ~= "windows" then
                lines[#lines + 1] = string.format("target_link_libraries(%s PRIVATE m)", libName)
            end
            lines[#lines + 1] = string.format(
                "set_target_properties(%s PROPERTIES OUTPUT_NAME %s VERSION %s SOVERSION %s)",
                libName, libName, ver, sover)
            lines[#lines + 1] = string.format(
                "install(TARGETS %s ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)",
                libName)
            if #headers > 0 then
                local hList = {}
                for _, h in ipairs(headers) do
                    hList[#hList + 1] = '"${BROTLI_SRC}/' .. tostring(h):gsub("\\", "/") .. '"'
                end
                lines[#lines + 1] = "install(FILES " .. table.concat(hList, " ") .. " DESTINATION include/brotli)"
            end
            c.fs.mkdirs(cmSrc)
            c.fs.write(util.join(cmSrc, "CMakeLists.txt"), table.concat(lines, "\n") .. "\n")
        end,
        cmake = { source = cmSrc, generator = "Ninja" },
        post_install = function(c)
            local lic = util.join(c.src, "LICENSE")
            if c.fs.isfile(lic) then
                c.fs.mkdirs(util.join(c.prefix, "share", "doc", libName))
                c.fs.copy(lic, util.join(c.prefix, "share", "doc", libName, "LICENSE"))
            end
            local names = atomic.shared_lib_names(libName, ver, sover, targetOs)
            local findDeps, linkLibs, pcReqs = {}, {}, {}
            if comDep then
                if comDep.scope ~= "system" and comDep.key then
                    findDeps[#findDeps + 1] = { package = "brotlicommon", target = "brotli::common", key = comDep.key }
                    linkLibs[#linkLibs + 1] = "brotli::common"
                else
                    linkLibs[#linkLibs + 1] = "brotlicommon"
                end
                pcReqs[#pcReqs + 1] = "libbrotlicommon"
            end
            if targetOs ~= "windows" then linkLibs[#linkLibs + 1] = "m" end
            atomic.write_cmake_config({
                prefix = c.prefix,
                package = libName,
                target = spec.cmake_target,
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                find_deps = findDeps,
                link_libraries = linkLibs,
            })
            atomic.write_pc({
                prefix = c.prefix,
                name = "lib" .. libName,
                file = "lib" .. libName,
                description = spec.description or ("Brotli " .. libName .. " library"),
                version = ver,
                requires = pcReqs,
                libs = { "-l" .. libName },
                libs_private = (targetOs ~= "windows") and { "-lm" } or {},
            })
        end,
        exports = {
            includes = { "@PREFIX@/include" },
            libdirs = { "@LIBDIR@" },
            libs = { libName },
            binaries = {},
        },
    }
    local res = def.build(ctx)
    res.linkage = isShared and "shared" or "static"
    return res
end

return M
