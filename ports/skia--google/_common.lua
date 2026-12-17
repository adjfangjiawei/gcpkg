-- Behavior-only Atomic Build Engine for `ports/skia--google/*` (Red Line 5: ZERO static data in Lua!).
-- All source lists, per-atom compile flags, external third-party dep bindings, global flattenable
-- registration tables, and version metadata are loaded declaratively from `atoms.yaml` and `platform_macros.yaml`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function load_yaml_sibling(ctx, filename)
    local p = util.join(ctx.port_dir, "..", filename)
    local text = assert(ctx.fs.read(p), "skia/_common: missing declarative data file " .. tostring(p))
    return yaml.parse(text) or {}
end

local function load_catalog(ctx)
    return load_yaml_sibling(ctx, "atoms.yaml")
end

local function append_all(dst, items)
    for _, v in ipairs(items or {}) do
        dst[#dst + 1] = v
    end
end

local function first_inc(dep)
    if not dep then return nil end
    if type(dep.includes) == "table" and dep.includes[1] then return dep.includes[1] end
    if dep.prefix then return util.join(dep.prefix, "include") end
    return nil
end

local function resolve_ext_dep(ctx, extDesc)
    for _, portId in ipairs(extDesc.ports or {}) do
        local d = ctx.dep(portId)
        if d then return d end
    end
    return nil
end

local function index_ext_deps(catalog)
    local byId = {}
    for _, e in ipairs(catalog.external_deps or {}) do
        byId[e.id] = e
    end
    return byId
end

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    local cat = load_catalog(ctx)
    return ctx.use(cat.meta.plugin_deps.recipe).resolve_inputs(ctx)
end

local function resolve_sys_libs(sysMap, prof)
    local out = {}
    local key = (prof.os == "windows") and "windows"
        or ((prof.os == "macos" or prof.os == "darwin") and "macos"
        or ((prof.os == "android") and "android" or "posix_non_macos"))
    for _, lib in ipairs((sysMap and sysMap[key]) or {}) do
        out[#out + 1] = lib
    end
    return out
end

local function resolve_atom_name(ctx, legacySpec)
    if type(legacySpec) == "table" and legacySpec.atom_name then
        return legacySpec.atom_name
    end
    local fromName = tostring(ctx.name or ""):match("([^/]+)$")
    if fromName and fromName ~= "" then return fromName end
    return tostring(ctx.port_dir or ""):gsub("\\", "/"):match("([^/]+)$")
end

local function formal_fetch_if_source(ctx)
    local src = ctx.mode_def and ctx.mode_def.source
    if src and src.url then
        local cached = (src.sha256 ~= nil and src.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down))
        ctx.sim:fetch_source(src.url, src.sha256, { cached = cached })
    end
end

local function base_cxx_flags(meta, prof)
    local flags = {}
    local key = (prof.os == "windows") and "windows" or "posix"
    append_all(flags, meta.cxx_flags and meta.cxx_flags[key])
    return flags
end

local function resolve_atom_cflags(spec, prof)
    local flags = {}
    if type(spec.extra_cflags) == "table" then
        if spec.extra_cflags[1] ~= nil then
            append_all(flags, spec.extra_cflags)
        else
            local key = (prof.os == "windows") and "windows" or "posix"
            append_all(flags, spec.extra_cflags[key])
        end
    end
    return flags
end

local function resolve_platform_defines(ctx, atomic, prof)
    local pmRaw = load_yaml_sibling(ctx, "platform_macros.yaml")
    local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
    local defs = {}
    local ks = util.keys(macros)
    for _, k in ipairs(ks) do
        local v = macros[k]
        if v == true then
            defs[#defs + 1] = k
        elseif v ~= false and v ~= nil then
            defs[#defs + 1] = k .. "=" .. tostring(v)
        end
    end
    return defs, macros
end

local function copy_tree_matching(fs, srcRoot, dstRoot, patterns)
    if not fs.isdir(srcRoot) then return end
    for _, rel in ipairs(fs.walk_files(srcRoot) or {}) do
        local ok = false
        for _, pat in ipairs(patterns) do
            if rel:match(pat) then ok = true; break end
        end
        if ok then
            local dstF = util.join(dstRoot, rel)
            fs.mkdirs(util.dirname(dstF))
            fs.copy(util.join(srcRoot, rel), dstF)
        end
    end
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local recipe = ctx.use(meta.plugin_deps.recipe)
            local atomic = recipe.atomic
            local tc = ctx.use(meta.plugin_deps.toolchain)
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or meta.version)
            atomic.check_version_range(ctx.name, ver, meta.version_min, meta.version_max)

            local srcDir = recipe.acquire_source(ctx)
            local _, macros = resolve_platform_defines(ctx, atomic, prof)

            local pubRoot = util.join(ctx.prefix, meta.public_inc_subdir)
            local pubIncDir = util.join(pubRoot, "include")
            local privRoot = util.join(ctx.prefix, meta.internal_inc_subdir)
            fs.mkdirs(pubIncDir)
            fs.mkdirs(privRoot)

            -- Install canonical public Skia headers (`include/<subdir>/**/*.h`) excluding vendored third_party
            for _, sub in ipairs(meta.public_include_subdirs or {}) do
                copy_tree_matching(fs, util.join(srcDir, "include", sub), util.join(pubIncDir, sub), { "%.h$" })
            end

            -- Install canonical public Skia module headers (`modules/<mod>/include/**/*.h` + `modules/skcms/*.h`)
            for _, mhdr in ipairs(meta.module_public_headers or {}) do
                copy_tree_matching(fs, util.join(srcDir, mhdr.src), util.join(pubRoot, mhdr.dst), mhdr.patterns or { "%.h$" })
            end

            -- Render L0 pure-platform SkUserConfig override header into `include/config/SkUserConfig.h`
            atomic.render_config_h({
                output = util.join(pubIncDir, "config", "SkUserConfig.h"),
                macros = macros,
                guard = meta.config_guard,
            })

            -- Install internal source headers (`src/**/*.h`, `src/sksl/generated/*.sksl`, `modules/**/src/*.h`)
            for _, ihdr in ipairs(meta.internal_header_trees or {}) do
                copy_tree_matching(fs, util.join(srcDir, ihdr.src), util.join(privRoot, ihdr.dst), ihdr.patterns or { "%.h$" })
            end

            local lic = util.join(srcDir, meta.license_file)
            if fs.isfile(lic) then
                fs.mkdirs(util.join(ctx.prefix, meta.doc_subdir))
                fs.copy(lic, util.join(ctx.prefix, meta.doc_subdir, meta.license_file))
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = meta.config_cmake_package,
                target = meta.config_cmake_target,
                version = ver,
                kind = "INTERFACE",
                include_dirs = { meta.public_inc_subdir, meta.public_inc_subdir .. "/include" },
                compile_features = { "cxx_std_20" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = meta.config_pc_name,
                file = meta.config_pc_name,
                description = "Skia L0 pure-platform config and canonical public/internal headers",
                version = ver,
                libs = {},
                cflags = { "-I${includedir}/skia", "-I${includedir}/skia/include" },
            })
            return {
                includes = { pubRoot, pubIncDir },
                libdirs = {},
                libs = {},
                cmake_package = meta.config_cmake_package,
                cmake_target = meta.config_cmake_target,
                pc_name = meta.config_pc_name,
            }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local ver = tostring(ctx.version or meta.version)
            local fprefix = ctx.final_prefix or ctx.prefix
            local facts = ctx.target_facts or {}
            formal_fetch_if_source(ctx)

            local pubRoot = util.join(ctx.prefix, meta.public_inc_subdir)
            local pubIncDir = util.join(pubRoot, "include")
            local privRoot = util.join(ctx.prefix, meta.internal_inc_subdir)
            vfs.mkdirs(util.join(pubIncDir, "config"))
            vfs.mkdirs(util.join(pubIncDir, "core"))
            vfs.mkdirs(util.join(pubRoot, "modules", "skcms"))
            vfs.mkdirs(util.join(privRoot, "src", "core"))

            vfs.write(util.join(pubIncDir, "config", "SkUserConfig.h"), "/* formal SkUserConfig.h */\n")
            vfs.write(util.join(pubIncDir, "core", "SkCanvas.h"), "/* formal SkCanvas.h " .. ver .. " */\n")
            vfs.write(util.join(pubRoot, "modules", "skcms", "skcms.h"), "/* formal skcms.h */\n")

            local pcDir = util.join(ctx.prefix, "lib", "pkgconfig")
            local cmDir = util.join(ctx.prefix, "lib", "cmake", meta.config_cmake_package)
            vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            vfs.write(util.join(pcDir, meta.config_pc_name .. ".pc"), "Name: " .. meta.config_pc_name .. "\nVersion: " .. ver .. "\n")
            vfs.write(util.join(cmDir, meta.config_cmake_package .. "Config.cmake"), "# formal " .. meta.config_cmake_target .. "\n")

            ctx.intent.record("config_render", ctx.name, {
                version = ver,
                os = tostring(facts.os or "linux"),
                arch = tostring(facts.arch or "x86_64"),
            }, "ok")
            return {
                includes = {
                    util.join(fprefix, meta.public_inc_subdir),
                    util.join(fprefix, meta.public_inc_subdir, "include"),
                },
                libdirs = {},
                libs = {},
                cmake_package = meta.config_cmake_package,
                cmake_target = meta.config_cmake_target,
                pc_name = meta.config_pc_name,
            }
        end,
    }
end

function M.atom(legacySpec)
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local atomName = resolve_atom_name(ctx, legacySpec)
            local spec = assert(cat.atoms and cat.atoms[atomName], "skia/_common: unknown atom '" .. tostring(atomName) .. "' in atoms.yaml")

            local recipe = ctx.use(meta.plugin_deps.recipe)
            local atomic = recipe.atomic
            local tc = ctx.use(meta.plugin_deps.toolchain)
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or meta.version)
            atomic.check_version_range(ctx.name, ver, meta.version_min, meta.version_max)

            local cfgDep = assert(ctx.dep(meta.config_port), "missing " .. meta.config_port)
            local srcDir = recipe.acquire_source(ctx)
            local af = ctx.active_features or {}

            local pubRoot = util.join(cfgDep.prefix, meta.public_inc_subdir)
            local pubIncDir = util.join(pubRoot, "include")
            local privRoot = util.join(cfgDep.prefix, meta.internal_inc_subdir)
            local incDirs = { pubRoot, privRoot, srcDir }
            for _, rel in ipairs(spec.extra_internal_inc_rels or {}) do
                incDirs[#incDirs + 1] = util.join(pubRoot, rel)
                incDirs[#incDirs + 1] = util.join(privRoot, rel)
            end

            local defs = {}
            append_all(defs, meta.common_defines)
            append_all(defs, spec.extra_defines)

            -- Architecture-specific macro guards (e.g., SKCMS_DISABLE_HSW/SKX on non-x86_64)
            if type(spec.non_x86_64_defines) == "table" and prof.arch ~= "x86_64" then
                append_all(defs, spec.non_x86_64_defines)
            end

            -- Feature-scoped defines declared in atoms.yaml
            for featName, featDefs in pairs(spec.feature_defines or {}) do
                if af[featName] == true then
                    append_all(defs, featDefs)
                end
            end

            -- External third-party dep bindings ONLY for deps explicitly attached to this atom
            local extById = index_ext_deps(cat)
            for _, bind in ipairs(spec.dep_binds or {}) do
                local extDesc = assert(extById[bind.ext], "skia/_common: unknown ext dep '" .. tostring(bind.ext) .. "'")
                local dep = resolve_ext_dep(ctx, extDesc)
                if dep then
                    append_all(defs, bind.defines)
                    local inc = first_inc(dep)
                    if inc then incDirs[#incDirs + 1] = inc end
                end
            end

            local rawSrcs = {}
            append_all(rawSrcs, spec.sources)
            if type(spec.os_sources) == "table" then
                if prof.os == "windows" then
                    append_all(rawSrcs, spec.os_sources.windows)
                elseif prof.os == "macos" or prof.os == "darwin" then
                    append_all(rawSrcs, spec.os_sources.macos)
                    append_all(rawSrcs, spec.os_sources.posix)
                elseif prof.os == "android" then
                    append_all(rawSrcs, spec.os_sources.android)
                    append_all(rawSrcs, spec.os_sources.posix)
                else
                    append_all(rawSrcs, spec.os_sources.linux)
                    append_all(rawSrcs, spec.os_sources.posix)
                end
            end

            local perFileRules = spec.patch_file_rules or {}
            local sources = {}
            for _, rel in ipairs(rawSrcs) do
                local p = util.join(srcDir, rel)
                assert(fs.isfile(p), "skia/" .. atomName .. ": missing upstream source " .. tostring(rel))
                local ruleName = perFileRules[rel]
                if ruleName then
                    local rules = assert(cat.patch_rules and cat.patch_rules[ruleName], "missing patch_rule " .. tostring(ruleName))
                    local dst = util.join(ctx.build_dir, "patched", atomName, util.basename(p))
                    atomic.patch_file_anchors(p, dst, rules, { port = ctx.name, fs = ctx.fs })
                    p = dst
                end
                sources[#sources + 1] = p
            end

            local cflags = base_cxx_flags(meta, prof)
            append_all(cflags, resolve_atom_cflags(spec, prof))

            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                languages = "CXX",
                sources = sources,
                include_dirs = util.uniq(incDirs),
                defines = util.uniq(defs),
                cflags = cflags,
            })

            -- Promote standalone public headers (e.g. src/base/SkBase64.h -> <prefix>/include/skia/src/base/SkBase64.h)
            local atomIncRoot = util.join(ctx.prefix, meta.public_inc_subdir)
            local hasStandaloneHdrs = false
            for _, relHdr in ipairs(spec.standalone_headers or {}) do
                local srcHdr = util.join(privRoot, relHdr)
                if not fs.isfile(srcHdr) then srcHdr = util.join(pubRoot, relHdr) end
                assert(fs.isfile(srcHdr), "skia/" .. atomName .. ": missing standalone header " .. tostring(relHdr))
                local dstHdr = util.join(atomIncRoot, relHdr)
                fs.mkdirs(util.dirname(dstHdr))
                fs.copy(srcHdr, dstHdr)
                hasStandaloneHdrs = true
            end

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, meta.soversion, prof.os)
            local atomFindDeps = {}
            local atomLinkTargets = {}
            local atomPcReqs = { meta.config_pc_name }
            if cfgDep.key then
                atomFindDeps[#atomFindDeps + 1] = {
                    package = cfgDep.cmake_package or meta.config_cmake_package,
                    target = cfgDep.cmake_target or meta.config_cmake_target,
                    key = cfgDep.key,
                }
                atomLinkTargets[#atomLinkTargets + 1] = cfgDep.cmake_target or meta.config_cmake_target
            end
            for _, depAtom in ipairs(spec.atom_deps or {}) do
                local dm = ctx.dep(meta.port_prefix .. "/" .. depAtom)
                if dm and dm.key then
                    local dspec = cat.atoms[depAtom]
                    local dpkg = dm.cmake_package or (dspec and dspec.cmake_package)
                    local dtgt = dm.cmake_target or (dspec and dspec.cmake_target)
                    if dpkg and dtgt then
                        atomFindDeps[#atomFindDeps + 1] = { package = dpkg, target = dtgt, key = dm.key }
                        atomLinkTargets[#atomLinkTargets + 1] = dtgt
                    end
                    local dpc = dm.pc_name or (dspec and dspec.pc_name)
                    if dpc then atomPcReqs[#atomPcReqs + 1] = dpc end
                end
            end
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                include_dirs = hasStandaloneHdrs and { meta.public_inc_subdir, "include" } or { "include" },
                find_deps = atomFindDeps,
                link_libraries = atomLinkTargets,
                compile_features = { "cxx_std_20" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("Skia atomic unit: " .. atomName),
                version = ver,
                requires = util.uniq(atomPcReqs),
                libs = { "-l" .. spec.lib_name },
                cflags = hasStandaloneHdrs and { "-I${includedir}/skia" } or {},
            })
            local retIncs = {}
            if hasStandaloneHdrs then retIncs[#retIncs + 1] = atomIncRoot end
            retIncs[#retIncs + 1] = pubRoot
            retIncs[#retIncs + 1] = pubIncDir
            if type(spec.extra_public_inc_rel) == "string" and spec.extra_public_inc_rel ~= "" then
                retIncs[#retIncs + 1] = util.join(pubRoot, spec.extra_public_inc_rel)
            end
            return {
                linkage = "static",
                includes = retIncs,
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local atomName = resolve_atom_name(ctx, legacySpec)
            local spec = assert(cat.atoms and cat.atoms[atomName], "formal skia/_common: unknown atom '" .. tostring(atomName) .. "'")
            local ver = tostring(ctx.version or meta.version)
            local fprefix = ctx.final_prefix or ctx.prefix
            formal_fetch_if_source(ctx)

            local cfgDep = assert(ctx.dep(meta.config_port), "formal skia/" .. atomName .. ": missing " .. meta.config_port)
            local pubRoot = util.join(cfgDep.prefix, meta.public_inc_subdir)
            local pubIncDir = util.join(pubRoot, "include")

            local stageLib = util.join(ctx.prefix, "lib")
            local pcDir = util.join(stageLib, "pkgconfig")
            local cmDir = util.join(stageLib, "cmake", spec.cmake_package)
            vfs.mkdirs(stageLib); vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)

            local isWin = ((ctx.target_facts and ctx.target_facts.os) == "windows")
            local archiveFile = isWin and (spec.lib_name .. ".lib") or ("lib" .. spec.lib_name .. ".a")
            vfs.write(util.join(stageLib, archiveFile), "!<arch>\n# formal " .. spec.lib_name .. " " .. ver .. "\n")
            vfs.write(util.join(pcDir, spec.pc_name .. ".pc"), "Name: " .. spec.pc_name .. "\nVersion: " .. ver .. "\nLibs: -L${libdir} -l" .. spec.lib_name .. "\n")
            vfs.write(util.join(cmDir, spec.cmake_package .. "Config.cmake"), "# formal " .. spec.cmake_target .. "\n")

            ctx.intent.record("compile_atom", ctx.name, {
                atom = atomName,
                lib_name = spec.lib_name,
                source_count = #(spec.sources or {}),
            }, "ok")
            return {
                linkage = "static",
                includes = { pubRoot, pubIncDir },
                libdirs = { util.join(fprefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.libskia()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local recipe = ctx.use(meta.plugin_deps.recipe)
            local atomic = recipe.atomic
            local tc = ctx.use(meta.plugin_deps.toolchain)
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or meta.version)
            local sover = tostring(meta.soversion)
            local af = ctx.active_features or {}
            local isShared = (af.shared == true)
            atomic.check_version_range(ctx.name, ver, meta.version_min, meta.version_max)

            local cfgDep = assert(ctx.dep(meta.config_port), "missing " .. meta.config_port)
            local srcDir = recipe.acquire_source(ctx)
            local pubRoot = util.join(cfgDep.prefix, meta.public_inc_subdir)
            local privRoot = util.join(cfgDep.prefix, meta.internal_inc_subdir)

            local glueIncDirs = { pubRoot, privRoot, srcDir }
            local glueDefs = {}
            append_all(glueDefs, meta.common_defines)
            if isShared then glueDefs[#glueDefs + 1] = "SKIA_DLL" end

            local extLibs, rpathDeps, findDeps, linkTargets, pcReqs = {}, {}, {}, {}, {}
            for _, extDesc in ipairs(cat.external_deps or {}) do
                local dep = resolve_ext_dep(ctx, extDesc)
                if dep then
                    append_all(glueDefs, extDesc.glue_defines)
                    local p = assert(atomic.find_dep_lib(dep, extDesc.libs, { fs = ctx.fs }),
                        "skia/libskia: missing library for " .. tostring(dep.name or extDesc.cmake_package))
                    extLibs[#extLibs + 1] = p
                    local inc = first_inc(dep)
                    if inc then glueIncDirs[#glueIncDirs + 1] = inc end
                    if dep.scope ~= "system" and dep.key then
                        rpathDeps[#rpathDeps + 1] = dep.key
                        findDeps[#findDeps + 1] = {
                            package = dep.cmake_package or extDesc.cmake_package,
                            target = dep.cmake_target or extDesc.cmake_target,
                            key = dep.key,
                        }
                        linkTargets[#linkTargets + 1] = dep.cmake_target or extDesc.cmake_target
                    else
                        linkTargets[#linkTargets + 1] = extDesc.libs[1]
                    end
                    pcReqs[#pcReqs + 1] = dep.pc_name or extDesc.pc
                end
            end

            -- Generate thin-assembly SkFlattenable global registration glue for ONLY enabled atoms
            local glueGenDir = util.join(ctx.build_dir, "glue-gen")
            fs.mkdirs(glueGenDir)
            local regHeaders, effectCalls, imgFilterCalls = {}, {}, {}
            for _, entry in ipairs(cat.flattenable_registry or {}) do
                if ctx.dep(meta.port_prefix .. "/" .. entry.atom) then
                    append_all(regHeaders, entry.headers)
                    append_all(effectCalls, entry.effect_calls)
                    append_all(imgFilterCalls, entry.imagefilter_calls)
                end
            end
            local initLines = { '#include "include/core/SkFlattenable.h"' }
            for _, h in ipairs(util.uniq(regHeaders)) do
                initLines[#initLines + 1] = '#include "' .. h .. '"'
            end
            initLines[#initLines + 1] = "void SkFlattenable::PrivateInitializer::InitEffects() {"
            for _, c in ipairs(effectCalls) do initLines[#initLines + 1] = "    " .. c end
            initLines[#initLines + 1] = "}"
            initLines[#initLines + 1] = "void SkFlattenable::PrivateInitializer::InitImageFilters() {"
            for _, c in ipairs(imgFilterCalls) do initLines[#initLines + 1] = "    " .. c end
            initLines[#initLines + 1] = "}"
            local initGluePath = util.join(glueGenDir, "gcpkg_skia_global_init.cpp")
            fs.write(initGluePath, table.concat(initLines, "\n") .. "\n")

            local glueSources = { initGluePath }
            -- Thin-assembly core glue sources (e.g. src/core/SkGlobalInitialization_core.cpp)
            for _, relGlue in ipairs(meta.glue_sources or {}) do
                local gp = util.join(srcDir, relGlue)
                assert(fs.isfile(gp), "skia/libskia: missing glue source " .. tostring(relGlue))
                glueSources[#glueSources + 1] = gp
            end
            -- Include upstream *_none.cpp stubs ONLY when the corresponding optional atom is disabled
            for _, stub in ipairs(cat.disabled_stubs or {}) do
                if not ctx.dep(meta.port_prefix .. "/" .. stub.when_missing_atom) then
                    local sp = util.join(srcDir, stub.source)
                    assert(fs.isfile(sp), "skia/libskia: missing disabled stub " .. tostring(stub.source))
                    glueSources[#glueSources + 1] = sp
                end
            end

            -- Collect pre-built static atomic archives (ZERO recompilation of any atom .cpp!)
            local atomArchives = {}
            for _, atomName in ipairs(cat.libskia_atoms_order or {}) do
                local dm = ctx.dep(meta.port_prefix .. "/" .. atomName)
                if dm then
                    local spec = cat.atoms[atomName]
                    atomArchives[#atomArchives + 1] = assert(
                        atomic.find_dep_lib(dm, { spec.lib_name }, { static_only = true, fs = ctx.fs }),
                        "skia/libskia: missing archive for " .. meta.port_prefix .. "/" .. atomName
                    )
                end
            end

            local sysLibs = resolve_sys_libs(meta.sys_libs, prof)
            local allLinkLibs = {}
            append_all(allLinkLibs, extLibs)
            append_all(allLinkLibs, sysLibs)

            atomic.assemble_library(ctx, {
                lib_name = meta.lib_name,
                version = ver,
                soversion = sover,
                shared = isShared,
                languages = "CXX",
                atom_archives = atomArchives,
                glue_sources = glueSources,
                include_dirs = util.uniq(glueIncDirs),
                defines = util.uniq(glueDefs),
                cflags = base_cxx_flags(meta, prof),
                link_libs = allLinkLibs,
                dep_keys = util.uniq(rpathDeps),
            })
            local names = atomic.shared_lib_names(meta.lib_name, ver, sover, prof.os)

            -- Copy canonical public headers from L0 config into libskia prefix for self-contained consumption
            local dstPubRoot = util.join(ctx.prefix, meta.public_inc_subdir)
            copy_tree_matching(fs, pubRoot, dstPubRoot, { "%.h$" })
            local docSrc = util.join(cfgDep.prefix, meta.doc_subdir, meta.license_file)
            if fs.isfile(docSrc) then
                fs.mkdirs(util.join(ctx.prefix, meta.doc_subdir))
                fs.copy(docSrc, util.join(ctx.prefix, meta.doc_subdir, meta.license_file))
            end

            local fullLinkTargets = {}
            append_all(fullLinkTargets, linkTargets)
            append_all(fullLinkTargets, sysLibs)
            local libsPrivate = {}
            for _, s in ipairs(sysLibs) do libsPrivate[#libsPrivate + 1] = "-l" .. s end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = meta.cmake_package,
                target = meta.cmake_target,
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                include_dirs = { meta.public_inc_subdir, meta.public_inc_subdir .. "/include" },
                find_deps = findDeps,
                link_libraries = fullLinkTargets,
                compile_definitions = isShared and { "SKIA_DLL" } or {},
                compile_features = { "cxx_std_20" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = meta.pc_name,
                file = meta.pc_name,
                description = "Skia 2D graphics library (thin-assembled from zero-bucket atoms)",
                version = ver,
                requires_private = util.uniq(pcReqs),
                libs = { "-l" .. meta.lib_name },
                cflags = isShared and { "-DSKIA_DLL", "-I${includedir}/skia", "-I${includedir}/skia/include" }
                    or { "-I${includedir}/skia", "-I${includedir}/skia/include" },
                libs_private = libsPrivate,
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { dstPubRoot, util.join(dstPubRoot, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { meta.lib_name },
                defines = isShared and { "SKIA_DLL" } or {},
                cmake_package = meta.cmake_package,
                cmake_target = meta.cmake_target,
                pc_name = meta.pc_name,
            }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local ver = tostring(ctx.version or meta.version)
            local fprefix = ctx.final_prefix or ctx.prefix
            formal_fetch_if_source(ctx)
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            local cfgDep = assert(ctx.dep(meta.config_port), "formal skia/libskia: missing " .. meta.config_port)
            local linkedAtoms = {}
            for _, atomName in ipairs(cat.libskia_atoms_order or {}) do
                if ctx.dep(meta.port_prefix .. "/" .. atomName) then
                    linkedAtoms[#linkedAtoms + 1] = atomName
                end
            end
            local stagePub = util.join(ctx.prefix, meta.public_inc_subdir, "include", "core")
            local stageLib = util.join(ctx.prefix, "lib")
            local pcDir = util.join(stageLib, "pkgconfig")
            local cmDir = util.join(stageLib, "cmake", meta.cmake_package)
            vfs.mkdirs(stagePub); vfs.mkdirs(stageLib); vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            vfs.write(util.join(stagePub, "SkCanvas.h"), "/* formal libskia header " .. ver .. " */\n")
            local osName = tostring((ctx.target_facts and ctx.target_facts.os) or "linux")
            local libFile = isShared
                and (osName == "macos" and ("lib" .. meta.lib_name .. "." .. meta.soversion .. ".dylib")
                    or (osName == "windows" and (meta.lib_name .. ".dll")
                        or ("lib" .. meta.lib_name .. ".so." .. meta.soversion)))
                or (osName == "windows" and (meta.lib_name .. ".lib") or ("lib" .. meta.lib_name .. ".a"))
            vfs.write(util.join(stageLib, libFile), "FORMAL-ASSEMBLED-" .. ver .. "\n")
            vfs.write(util.join(pcDir, meta.pc_name .. ".pc"), "Name: " .. meta.pc_name .. "\nVersion: " .. ver .. "\nLibs: -L${libdir} -l" .. meta.lib_name .. "\n")
            vfs.write(util.join(cmDir, meta.cmake_package .. "Config.cmake"), "# formal " .. meta.cmake_target .. "\n")
            ctx.intent.record("assemble_lib", ctx.name, {
                version = ver, shared = isShared, atom_count = #linkedAtoms, cfg_prefix = cfgDep.prefix,
            }, "ok")
            return {
                linkage = isShared and "shared" or "static",
                includes = {
                    util.join(fprefix, meta.public_inc_subdir),
                    util.join(fprefix, meta.public_inc_subdir, "include"),
                },
                libdirs = { util.join(fprefix, "lib") },
                libs = { meta.lib_name },
                defines = isShared and { "SKIA_DLL" } or {},
                cmake_package = meta.cmake_package,
                cmake_target = meta.cmake_target,
                pc_name = meta.pc_name,
            }
        end,
    }
end

return M
