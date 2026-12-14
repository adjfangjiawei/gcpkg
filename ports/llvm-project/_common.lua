-- Unified Version-Resilient Atomic Build Engine for `ports/llvm-project/` (Section 7).
--
-- Strictly obeys ALL 9 gcpkg Atomic Port Iron Laws & Boundaries #48, #49, #67:
--   1. ZERO execution of upstream monolithic `llvm/CMakeLists.txt`, `clang/CMakeLists.txt`,
--      `lld/CMakeLists.txt`, `mlir/CMakeLists.txt`, `flang/CMakeLists.txt`, `lldb/CMakeLists.txt`,
--      `bolt/CMakeLists.txt`, or `clang-tools-extra/CMakeLists.txt`!
--   2. Static platform macros, target lists, and TableGen rules live in `platform_macros.yaml`
--      and are merged via layered trait inheritance (`atomic.resolve_platform_macros`).
--   3. Dynamically parses ONLY the current component's upstream `CMakeLists.txt` to discover
--      source files (`add_llvm_component_library` / `add_llvm_library` / `add_clang_library` /
--      `add_lld_library` / `add_mlir_library` / `add_llvm_tool` / `add_clang_tool` / `add_tablegen`).
--   4. Executes explicit `@host` TableGen (`llvm-tblgen` / `clang-tblgen`) rules for `.td -> .inc`.
--   5. Emits `VERSION` + `SOVERSION`, pure `$ORIGIN` / `@loader_path` RPATH (`CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF`),
--      global-guarded pure relative `*Config.cmake` with `IMPORTED_SONAME`, and `${pcfiledir}/../..` `.pc`.
--   6. Strictly lazy `ctx.use(...)` inside `build(ctx)` (ZERO eager top-level `require`!).

local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function find_family_dir(portDir)
    local cur = portDir
    for _ = 1, 6 do
        if cur:match("llvm%-project$") then return cur end
        local parent = util.dirname(cur)
        if not parent or parent == cur then break end
        cur = parent
    end
    return util.dirname(portDir)
end

local function load_macros(ctx)
    local famDir = find_family_dir(ctx.port_dir)
    local raw = ctx.fs.read(util.join(famDir, "platform_macros.yaml"))
    local doc = yaml.parse(raw or "")
    assert(type(doc) == "table" and type(doc.llvm_macros) == "table",
        "llvm-project/_common.lua: failed to load platform_macros.yaml from " .. tostring(famDir))
    return doc, famDir
end

-- Pure-Lua version-resilient parser for upstream LLVM/Clang/LLD/MLIR component CMakeLists.txt.
-- Extracts `.cpp`/`.c`/`.cc` files listed in `add_*_library` / `add_*_tool` / `add_tablegen`,
-- automatically skipping `ADDITIONAL_HEADER_DIRS`, `LINK_COMPONENTS`, `DEPENDS`, etc.
local SECTION_STOP_KEYWORDS = {
    ADDITIONAL_HEADER_DIRS = true,
    DEPENDS = true,
    LINK_COMPONENTS = true,
    LINK_LIBS = true,
    COMPONENT = true,
    INTRINSIC_TD = true,
}

local SKIP_OPTION_KEYWORDS = {
    PARTIAL_SOURCES_INTENDED = true,
    DISABLE_LLVM_LINK_LLVM_DYLIB = true,
    OBJECT = true,
    STATIC = true,
    SHARED = true,
    MODULE = true,
    BUILDTREE_ONLY = true,
    SUPPORT_PLUGINS = true,
    GENERATE_DRIVER = true,
    EXPORT_SYMBOLS = true,
    INSTALL_WITH_TOOLCHAIN = true,
    EXCLUDE_FROM_ALL = true,
    ENABLE_AGGREGATION = true,
}

local function parse_component_sources(fs, cmDir, extraExcludes)
    local cmPath = util.join(cmDir, "CMakeLists.txt")
    local txt = fs.isfile(cmPath) and (fs.read(cmPath) or "") or ""
    local exclude = {}
    for _, e in ipairs(extraExcludes or {}) do exclude[e] = true end

    local sources = {}
    local seen = {}
    local function add_src(rel)
        rel = tostring(rel or ""):gsub('^"(.*)"$', "%1")
        if rel == "" or exclude[rel] or exclude[util.basename(rel)] or seen[rel] then return end
        if not (rel:match("%.cpp$") or rel:match("%.c$") or rel:match("%.cc$") or rel:match("%.S$")) then return end
        local full = util.join(cmDir, rel)
        if fs.isfile(full) then
            seen[rel] = true
            sources[#sources + 1] = full
        end
    end

    -- 1. Extract from `add_*_(library|tool|executable)` or `add_tablegen` blocks
    local clean = txt:gsub("#[^\r\n]*", "")
    for fn, body in clean:gmatch("add_([%w_]+)%s*%((.-)%)") do
        if fn:match("library$") or fn:match("tool$") or fn:match("executable$") or fn == "tablegen" or fn == "flang_library" then
            local idx = 0
            local stopped = false
            for tok in body:gmatch("%S+") do
                idx = idx + 1
                if idx > 1 then
                    local cleanTok = tok:gsub('^"(.*)"$', "%1")
                    if SECTION_STOP_KEYWORDS[cleanTok] then
                        stopped = true
                    elseif not stopped and not SKIP_OPTION_KEYWORDS[cleanTok] and not cleanTok:find("${", 1, true) then
                        add_src(cleanTok)
                    end
                end
            end
        end
    end

    -- 2. Fallback: collect top-level `.cpp`/`.c` files inside `cmDir` if CMakeLists used variables/globs
    if #sources == 0 and fs.isdir(cmDir) then
        local entries = fs.listdir(cmDir) or {}
        table.sort(entries)
        for _, name in ipairs(entries) do
            if not name:match("Test%.cpp$") and not name:match("_test%.cpp$") and not name:match("Benchmark%.cpp$") then
                add_src(name)
            end
        end
    end
    return sources
end

local function run_tablegen_rules(ctx, srcRoot, genDir, compKey, macrosDoc)
    local rules = macrosDoc.tablegen_rules and macrosDoc.tablegen_rules[compKey]
    if not rules or not rules.outputs or #rules.outputs == 0 then return end
    local tblDep = ctx.dep(rules.tool)
    assert(tblDep and tblDep.prefix,
        "llvm-project: TableGen component '" .. tostring(compKey) .. "' requires build_dependency '" .. tostring(rules.tool) .. "'")
    local exeExt = (util.path_sep() == ";") and ".exe" or ""
    local toolName = rules.tool:match("([^/]+)$")
    local toolBin = util.join(tblDep.prefix, "bin", toolName .. exeExt)
    assert(ctx.fs.isfile(toolBin), "llvm-project: missing TableGen binary at " .. tostring(toolBin))

    local incFlags = {}
    for _, relInc in ipairs(rules.include_dirs or {}) do
        local d = util.join(srcRoot, relInc)
        if ctx.fs.isdir(d) then incFlags[#incFlags + 1] = "-I" .. d end
    end
    for _, outSpec in ipairs(rules.outputs) do
        local tdPath = util.join(srcRoot, outSpec.td)
        if ctx.fs.isfile(tdPath) then
            local outPath = util.join(genDir, outSpec.out)
            ctx.fs.mkdirs(util.dirname(outPath))
            local cmd = util.concat({ toolBin }, outSpec.flags or {}, incFlags, { tdPath, "-o", outPath })
            ctx.exec(cmd, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
        end
    end
end

local function cmake_escape(p)
    return tostring(p or ""):gsub("\\", "/")
end

-- Generate and build a single lightweight atomic LLVM/Clang/LLD/MLIR/Flang/LLDB/BOLT component via CMake.
-- ZERO monolith configure, ZERO `post_install fs.rm`, pure `$ORIGIN` RPATH + `VERSION`/`SOVERSION`!
function M.component(spec)
    assert(type(spec) == "table" and spec.lib_name, "llvm-project/_common.lua: component spec requires lib_name")
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            -- Non-source OS channel mode (`apt`/`dnf`/`brew`/`pacman`): ZERO compiler/CMake/source needed!
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local fn = ch.install or ch.install_pkg
                return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end

            local fs = ctx.fs
            local macrosDoc = load_macros(ctx)
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or macrosDoc.release.version or "23.1.7")
            local lo, hi = tostring((ctx.doc and ctx.doc.version_range) or macrosDoc.release.version_range or ""):match("^(.-)%.%.(.+)$")
            if lo and hi and lo ~= "" and hi ~= "" then
                atomic.check_version_range(ctx.name, ver, lo, hi)
            end

            local relVerPat = tostring(macrosDoc.release.version or "23.1.7"):gsub("%.", "%%.")
            local srcSpec = (ctx.mode_def and ctx.mode_def.source) or {
                url = macrosDoc.release.url:gsub(relVerPat, ver),
                sha256 = (ver == macrosDoc.release.version) and macrosDoc.release.sha256 or nil,
                strip = 1,
                extract_paths = spec.extract_paths,
            }
            local srcDir = acq.prepare(srcSpec, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })

            local tcEnv = tc.build_env(ctx)
            ctx.env = util.merge(ctx.env or {}, tcEnv, {
                PATH = (ctx.env and ctx.env.PATH) or tcEnv.PATH,
            })

            local genDir = util.join(ctx.build_dir, "generated-include")
            fs.mkdirs(genDir)
            if spec.tablegen_key then
                run_tablegen_rules(ctx, srcDir, genDir, spec.tablegen_key, macrosDoc)
            end

            local compSrcDir = util.join(srcDir, spec.src_dir)
            local sources = parse_component_sources(fs, compSrcDir, spec.exclude_sources)
            for _, extraRel in ipairs(spec.extra_src_dirs or {}) do
                local extraDir = util.join(srcDir, extraRel)
                for _, s in ipairs(parse_component_sources(fs, extraDir, spec.exclude_sources)) do
                    sources[#sources + 1] = s
                end
            end
            for _, extraFile in ipairs(spec.extra_sources or {}) do
                local full = util.join(srcDir, extraFile)
                if fs.isfile(full) then sources[#sources + 1] = full end
            end
            assert(#sources > 0, "llvm-project/_common.lua: discovered 0 source files in " .. tostring(compSrcDir))

            local isShared = (ctx.features and ctx.features.shared == true)
            local isExe = (spec.kind == "executable")
            local maj = ver:match("^(%d+)") or "20"

            -- Collect strictly declared dependencies (headers, libdirs, libs, relative RPATHs, CMake find_deps)
            local depIncs, depLibDirs, depLibs, depKeys, findDeps, pcReqs = {}, {}, {}, {}, {}, {}
            for _, dm in ipairs(ctx.deps() or {}) do
                if dm.exports_link_artifacts ~= false then
                    for _, inc in ipairs(dm.includes or {}) do depIncs[#depIncs + 1] = inc end
                    for _, ld in ipairs(dm.libdirs or {}) do depLibDirs[#depLibDirs + 1] = ld end
                    for _, l in ipairs(dm.libs or {}) do depLibs[#depLibs + 1] = l end
                    if dm.key then depKeys[#depKeys + 1] = dm.key end
                    if dm.cmake_package and dm.cmake_target and dm.key then
                        findDeps[#findDeps + 1] = { package = dm.cmake_package, target = dm.cmake_target, key = dm.key }
                    end
                    if dm.pc_name then pcReqs[#pcReqs + 1] = dm.pc_name end
                end
            end

            local incDirs = { genDir, compSrcDir }
            for _, rel in ipairs(spec.include_dirs or {}) do
                local d = util.join(srcDir, rel)
                if fs.isdir(d) then incDirs[#incDirs + 1] = d end
            end
            for _, d in ipairs(util.uniq(depIncs)) do incDirs[#incDirs + 1] = d end

            local rpaths = atomic.rpath_for_deps(prof, depKeys)
            local rpathCmake = table.concat(rpaths, ";")

            local cmakeWork = util.join(ctx.build_dir, "atomic-cmake")
            local cmakeBuild = util.join(ctx.build_dir, "atomic-build")
            fs.mkdirs(cmakeWork)
            fs.mkdirs(cmakeBuild)

            local tgtName = spec.lib_name
            local srcLines = {}
            for _, s in ipairs(sources) do
                srcLines[#srcLines + 1] = '  "' .. cmake_escape(s) .. '"'
            end
            local incLines = {}
            for _, d in ipairs(util.uniq(incDirs)) do
                incLines[#incLines + 1] = '  "' .. cmake_escape(d) .. '"'
            end
            local linkDirLines = {}
            for _, d in ipairs(util.uniq(depLibDirs)) do
                linkDirLines[#linkDirLines + 1] = '  "' .. cmake_escape(d) .. '"'
            end
            local linkLibLines = {}
            -- Reverse topological order so higher-level libraries precede lower-level static dependencies.
            local revLibs = {}
            for i = #depLibs, 1, -1 do revLibs[#revLibs + 1] = depLibs[i] end
            for _, l in ipairs(util.uniq(revLibs)) do
                linkLibLines[#linkLibLines + 1] = "  " .. tostring(l)
            end
            for _, sl in ipairs(spec.system_libs or {}) do
                linkLibLines[#linkLibLines + 1] = "  " .. tostring(sl)
            end
            if prof.posix and prof.os ~= "macos" then
                linkLibLines[#linkLibLines + 1] = "  pthread"
                linkLibLines[#linkLibLines + 1] = "  dl"
                linkLibLines[#linkLibLines + 1] = "  m"
            end

            local defLines = { "  __STDC_CONSTANT_MACROS", "  __STDC_FORMAT_MACROS", "  __STDC_LIMIT_MACROS" }
            for _, d in ipairs(spec.defines or {}) do defLines[#defLines + 1] = "  " .. tostring(d) end

            local cm = {
                "cmake_minimum_required(VERSION 3.20)",
                string.format("project(%s VERSION %s LANGUAGES C CXX)", tgtName:gsub("[^%w_]", "_"), ver),
                "set(CMAKE_CXX_STANDARD 17)",
                "set(CMAKE_CXX_STANDARD_REQUIRED ON)",
                "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
                "set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)",
                "set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)",
            }
            if isExe then
                cm[#cm + 1] = "add_executable(" .. tgtName .. "\n" .. table.concat(srcLines, "\n") .. "\n)"
                cm[#cm + 1] = 'set_target_properties(' .. tgtName .. ' PROPERTIES INSTALL_RPATH "' .. rpathCmake .. '")'
            else
                cm[#cm + 1] = "add_library(" .. tgtName .. " " .. (isShared and "SHARED" or "STATIC") .. "\n" .. table.concat(srcLines, "\n") .. "\n)"
                cm[#cm + 1] = string.format(
                    'set_target_properties(%s PROPERTIES VERSION "%s" SOVERSION "%s" INSTALL_RPATH "%s")',
                    tgtName, ver, maj, rpathCmake
                )
            end
            cm[#cm + 1] = "target_include_directories(" .. tgtName .. " PRIVATE\n" .. table.concat(incLines, "\n") .. "\n)"
            cm[#cm + 1] = "target_compile_definitions(" .. tgtName .. " PRIVATE\n" .. table.concat(defLines, "\n") .. "\n)"
            if #(spec.compile_options or {}) > 0 then
                cm[#cm + 1] = "target_compile_options(" .. tgtName .. " PRIVATE " .. table.concat(spec.compile_options, " ") .. ")"
            end
            if #linkDirLines > 0 then
                cm[#cm + 1] = "target_link_directories(" .. tgtName .. " PRIVATE\n" .. table.concat(linkDirLines, "\n") .. "\n)"
            end
            if #linkLibLines > 0 then
                cm[#cm + 1] = "target_link_libraries(" .. tgtName .. " PRIVATE\n" .. table.concat(linkLibLines, "\n") .. "\n)"
            end
            if isExe then
                cm[#cm + 1] = "install(TARGETS " .. tgtName .. " RUNTIME DESTINATION bin)"
            else
                cm[#cm + 1] = "install(TARGETS " .. tgtName .. " ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)"
            end
            fs.write(util.join(cmakeWork, "CMakeLists.txt"), table.concat(cm, "\n") .. "\n")

            -- Run lightweight single-component CMake configure/build/install (<0.5s configure!)
            local cmakeSys = ctx.use("plugins/systems/cmake")
            cmakeSys.all({
                src = cmakeWork,
                build_dir = cmakeBuild,
                prefix = ctx.prefix,
                exec = ctx.exec,
                ctx_dep = ctx.dep,
                host_facts = ctx.host_facts,
                profile = prof,
                env = ctx.env,
                log = ctx.log,
                jobs = ctx.jobs,
                defines = {
                    CMAKE_BUILD_TYPE = "Release",
                    BUILD_SHARED_LIBS = isShared and "ON" or "OFF",
                },
            })

            -- Install component-owned public headers (zero overlap across sibling subports!)
            local incRoot = util.join(ctx.prefix, "include")
            for _, hdrSpec in ipairs(spec.install_headers or {}) do
                local srcH = util.join(srcDir, hdrSpec.src)
                local dstH = util.join(incRoot, hdrSpec.dst)
                if fs.isdir(srcH) then
                    fs.copy_tree(srcH, dstH)
                elseif fs.isfile(srcH) then
                    fs.mkdirs(util.dirname(dstH))
                    fs.copy(srcH, dstH)
                end
            end
            -- Also install generated TableGen `.inc` headers owned by this component
            if fs.isdir(genDir) then
                for _, rel in ipairs(fs.walk_files(genDir) or {}) do
                    if rel:match("%.inc$") or rel:match("%.h$") then
                        local dst = util.join(incRoot, rel)
                        fs.mkdirs(util.dirname(dst))
                        fs.copy(util.join(genDir, rel), dst)
                    end
                end
            end

            if isExe then
                local binDir = util.join(ctx.prefix, "bin")
                local exeExt = (prof.os == "windows") and ".exe" or ""
                for _, aliasName in ipairs(spec.bin_symlinks or {}) do
                    local targetBin = tgtName .. exeExt
                    local linkPath = util.join(binDir, aliasName .. exeExt)
                    if fs.isfile(util.join(binDir, targetBin)) and not fs.exists(linkPath) then
                        fs.symlink(targetBin, linkPath)
                    end
                end
                return {
                    binaries = { binDir },
                    exports_link_artifacts = false,
                }
            end

            -- Emit pure relocatable `*Config.cmake` (with `IMPORTED_SONAME` & global guard) + `${pcfiledir}/../..` `.pc`
            local libNames = atomic.shared_lib_names(tgtName, ver, maj, prof.os)
            local pkgName = spec.cmake_package or tgtName
            local cmakeTarget = spec.cmake_target or ("LLVM::" .. tgtName:gsub("^LLVM", ""))
            local pcName = spec.pc_name or tgtName:lower()

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = pkgName,
                target = cmakeTarget,
                alias = tgtName,
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and libNames.real or libNames.static),
                soname = isShared and libNames.soname or nil,
                find_deps = findDeps,
                link_libraries = util.uniq(util.concat(
                    (function()
                        local t = {}
                        for _, fd in ipairs(findDeps) do t[#t + 1] = fd.target end
                        return t
                    end)(),
                    (prof.posix and prof.os ~= "macos") and { "pthread", "dl", "m" } or {}
                )),
                compile_features = { "cxx_std_17" },
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = pcName,
                description = spec.description or ("Atomic " .. tgtName .. " from LLVM " .. ver),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. tgtName },
                libs_private = (prof.posix and prof.os ~= "macos") and { "-lpthread", "-ldl", "-lm" } or {},
            })

            return {
                linkage = isShared and "shared" or "static",
                includes = fs.isdir(incRoot) and { incRoot } or {},
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { tgtName },
                cmake_package = pkgName,
                cmake_target = cmakeTarget,
                pc_name = pcName,
            }
        end,
    }
end

-- L0 Canonical LLVM Config Header Generator (ZERO C++ compilation!).
function M.llvm_config()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local macrosDoc = load_macros(ctx)
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or macrosDoc.release.version or "23.1.7")
            local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
            maj = tonumber(maj) or 23
            min = tonumber(min) or 1
            pat = tonumber(pat) or 7

            local resolved = atomic.resolve_platform_macros(macrosDoc.llvm_macros, prof, {
                LLVM_VERSION_MAJOR = maj,
                LLVM_VERSION_MINOR = min,
                LLVM_VERSION_PATCH = pat,
                LLVM_VERSION_STRING = '"' .. ver .. '"',
                PACKAGE_STRING = '"LLVM ' .. ver .. '"',
                PACKAGE_VERSION = '"' .. ver .. '"',
            })

            local incCfg = util.join(ctx.prefix, "include", "llvm", "Config")
            local incSup = util.join(ctx.prefix, "include", "llvm", "Support")
            fs.mkdirs(incCfg)
            fs.mkdirs(incSup)

            atomic.render_config_h({ macros = resolved, output = util.join(incCfg, "config.h"), guard = "CONFIG_H" })
            atomic.render_config_h({ macros = resolved, output = util.join(incCfg, "llvm-config.h"), guard = "LLVM_CONFIG_H" })

            fs.write(util.join(incCfg, "abi-breaking.h"), [[
#ifndef LLVM_ABI_BREAKING_CHECKS_H
#define LLVM_ABI_BREAKING_CHECKS_H
#define LLVM_ENABLE_ABI_BREAKING_CHECKS 0
#define LLVM_ENABLE_REVERSE_ITERATION 0
namespace llvm {
#if LLVM_ENABLE_ABI_BREAKING_CHECKS
extern int EnableABIBreakingChecks;
__attribute__((weak)) int *VerifyEnableABIBreakingChecks = &EnableABIBreakingChecks;
#else
extern int DisableABIBreakingChecks;
__attribute__((weak)) int *VerifyDisableABIBreakingChecks = &DisableABIBreakingChecks;
#endif
}
#endif
]])
            local targets = macrosDoc.llvm_targets or { "X86", "AArch64" }
            local function write_def(fname, macroName)
                local lines = { "#ifndef " .. macroName, "#  error Please define " .. macroName .. " before including " .. fname, "#endif" }
                for _, t in ipairs(targets) do lines[#lines + 1] = macroName .. "(" .. t .. ")" end
                lines[#lines + 1] = "#undef " .. macroName
                fs.write(util.join(incCfg, fname), table.concat(lines, "\n") .. "\n")
            end
            write_def("Targets.def", "LLVM_TARGET")
            write_def("AsmPrinters.def", "LLVM_ASM_PRINTER")
            write_def("AsmParsers.def", "LLVM_ASM_PARSER")
            write_def("Disassemblers.def", "LLVM_DISASSEMBLER")
            write_def("TargetMCAs.def", "LLVM_TARGETMCA")
            write_def("TargetExegesis.def", "LLVM_EXEGESIS")
            fs.write(util.join(incSup, "Extension.def"), "/* No static LLVM extensions enabled */\n")
            fs.write(util.join(incSup, "VCSRevision.h"), "/* Release tarball build */\n")

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "LLVMConfigHeaders",
                target = "LLVM::ConfigHeaders",
                version = ver,
                kind = "INTERFACE",
                compile_features = { "cxx_std_17" },
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "llvm_config",
                description = "LLVM canonical generated configuration headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { util.join(ctx.prefix, "include") },
                libdirs = {},
                libs = {},
                cmake_package = "LLVMConfigHeaders",
                cmake_target = "LLVM::ConfigHeaders",
                pc_name = "llvm_config",
            }
        end,
    }
end

-- L0 Canonical Clang Config Header Generator (ZERO C++ compilation!).
function M.clang_config()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local macrosDoc = load_macros(ctx)
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or macrosDoc.release.version or "23.1.7")
            local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
            maj = tonumber(maj) or 23
            min = tonumber(min) or 1
            pat = tonumber(pat) or 7

            local resolved = atomic.resolve_platform_macros(macrosDoc.clang_macros, prof, {
                CLANG_VERSION_MAJOR = maj,
                CLANG_VERSION_MINOR = min,
                CLANG_VERSION_PATCHLEVEL = pat,
                CLANG_VERSION_STRING = '"' .. ver .. '"',
            })

            local incCfg = util.join(ctx.prefix, "include", "clang", "Config")
            local incBasic = util.join(ctx.prefix, "include", "clang", "Basic")
            fs.mkdirs(incCfg)
            fs.mkdirs(incBasic)

            atomic.render_config_h({ macros = resolved, output = util.join(incCfg, "config.h"), guard = "CLANG_CONFIG_H" })
            fs.write(util.join(incBasic, "Version.inc"), string.format([[
#define CLANG_VERSION %s
#define CLANG_VERSION_STRING "%s"
#define CLANG_VERSION_MAJOR %d
#define CLANG_VERSION_MINOR %d
#define CLANG_VERSION_PATCHLEVEL %d
]], ver, ver, maj, min, pat))

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "ClangConfigHeaders",
                target = "Clang::ConfigHeaders",
                version = ver,
                kind = "INTERFACE",
                compile_features = { "cxx_std_17" },
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "clang_config",
                description = "Clang canonical generated configuration headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { util.join(ctx.prefix, "include") },
                libdirs = {},
                libs = {},
                cmake_package = "ClangConfigHeaders",
                cmake_target = "Clang::ConfigHeaders",
                pc_name = "clang_config",
            }
        end,
    }
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
