-- Behavior-only Atomic Build Engine for `ports/curl/*` (Red Line 5: ZERO static data in Lua!).
-- All source lists, patch anchors, protocol handlers, external dep descriptors, and versions
-- are loaded declaratively from `ports/curl/atoms.yaml` and `ports/curl/platform_macros.yaml`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function load_yaml_sibling(ctx, filename)
    local p = util.join(ctx.port_dir, "..", filename)
    local text = assert(ctx.fs.read(p), "curl/_common: missing declarative data file " .. tostring(p))
    return yaml.parse(text) or {}
end

local function load_catalog(ctx)
    return load_yaml_sibling(ctx, "atoms.yaml")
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
        or ((prof.posix and prof.os ~= "macos") and "posix_non_macos" or "macos")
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

local function apply_source_patch(ctx, atomic, srcPath, rules, subTag)
    local dst = util.join(ctx.build_dir, "patched", subTag, util.basename(srcPath))
    atomic.patch_file_anchors(srcPath, dst, rules, { port = ctx.name, fs = ctx.fs })
    return dst
end

local function append_all(dst, items)
    for _, v in ipairs(items or {}) do dst[#dst + 1] = v end
end

local function formal_fetch_if_source(ctx)
    local src = ctx.mode_def and ctx.mode_def.source
    if src and src.url then
        local cached = (src.sha256 ~= nil and src.sha256 ~= "" and not (ctx.faults and ctx.faults.network_down))
        ctx.sim:fetch_source(src.url, src.sha256, { cached = cached })
    end
end

local function formal_handle_channel(ctx, fallbackPkg, isCli, ver)
    local mode = tostring(ctx.mode or "source")
    local fprefix = ctx.final_prefix or ctx.prefix
    local vfs = ctx.fs
    local pkg = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or fallbackPkg
    if ctx.faults and ctx.faults.host_pkg_drifted then
        error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkg) .. "' drifted")
    end
    if ctx.mode_def and ctx.mode_def.mutates_host == true
       and ctx.target_facts and ctx.target_facts.allow_host_install == false then
        error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkg) .. "' via " .. mode .. " requires --allow-host-install")
    end
    ctx.intent.record("channel_install", ctx.name, { mode = mode, package = pkg }, "ok")
    if isCli then
        local isWin = ((ctx.target_facts and ctx.target_facts.os) == "windows")
        local exeName = isWin and (fallbackPkg .. ".exe") or fallbackPkg
        local stageBin = util.join(ctx.prefix, "bin")
        local finalBin = util.join(fprefix, "bin")
        vfs.mkdirs(stageBin)
        vfs.write(util.join(stageBin, exeName), "FORMAL-CHANNEL-" .. ver)
        return {
            scope = "system",
            portable = false,
            binaries = { finalBin },
            bin_map = { [fallbackPkg] = util.join(finalBin, exeName) },
            exports_link_artifacts = false,
        }
    end
    vfs.mkdirs(util.join(ctx.prefix, "include", "curl"))
    vfs.mkdirs(util.join(ctx.prefix, "lib"))
    vfs.write(util.join(ctx.prefix, "include", "curl", "curl.h"), "/* formal channel header */\n")
    vfs.write(util.join(ctx.prefix, "lib", "libcurl.so"), "ELF-FORMAL")
    return {
        scope = "system",
        portable = false,
        linkage = "shared",
        includes = { util.join(fprefix, "include") },
        libdirs = { util.join(fprefix, "lib") },
        libs = { "curl" },
    }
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
            local pmRaw = load_yaml_sibling(ctx, "platform_macros.yaml")
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            local af = ctx.active_features or {}
            if af["no-ipv6"] ~= true then
                macros.USE_IPV6 = 1
            end
            local curlOs = string.format('"%s-unknown-%s"', tostring(prof.arch or "x86_64"), tostring(prof.os or "linux"))
            macros.OS = curlOs
            macros.CURL_OS = curlOs

            local incDir = util.join(ctx.prefix, "include")
            local pubCurlDir = util.join(incDir, "curl")
            local privDir = util.join(ctx.prefix, meta.internal_inc_subdir)
            local cliPrivDir = util.join(ctx.prefix, meta.cli_internal_inc_subdir)
            fs.mkdirs(pubCurlDir)
            fs.mkdirs(privDir)
            fs.mkdirs(cliPrivDir)

            atomic.render_config_h({
                output = util.join(privDir, "curl_config.h"),
                macros = macros,
                guard = meta.config_guard,
            })

            local srcPub = util.join(srcDir, "include", "curl")
            for _, rel in ipairs(fs.walk_files(srcPub) or {}) do
                if rel:match("%.h$") then
                    fs.copy(util.join(srcPub, rel), util.join(pubCurlDir, rel))
                end
            end

            local srcLib = util.join(srcDir, "lib")
            for _, rel in ipairs(fs.walk_files(srcLib) or {}) do
                if rel:match("%.h$") then
                    local dstF = util.join(privDir, rel)
                    fs.mkdirs(util.dirname(dstF))
                    fs.copy(util.join(srcLib, rel), dstF)
                end
            end

            local srcCli = util.join(srcDir, "src")
            if fs.isdir(srcCli) then
                for _, rel in ipairs(fs.walk_files(srcCli) or {}) do
                    if rel:match("%.h$") then
                        local dstF = util.join(cliPrivDir, rel)
                        fs.mkdirs(util.dirname(dstF))
                        fs.copy(util.join(srcCli, rel), dstF)
                    end
                end
            end

            atomic.patch_file_anchors(
                util.join(srcLib, "urldata.h"),
                util.join(privDir, "urldata.h"),
                cat.urldata_patches or {},
                { port = ctx.name, fs = ctx.fs }
            )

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
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = meta.config_pc_name,
                file = meta.config_pc_name,
                description = "curl L0 pure-platform config and canonical headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { incDir },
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

            local pmRaw = load_yaml_sibling(ctx, "platform_macros.yaml")
            local osName = tostring(facts.os or "linux")
            local arch = tostring(facts.arch or "x86_64")
            local bits = (arch == "x86" or arch == "armv7" or arch == "wasm32") and "32" or "64"
            local macros = {}
            local function merge(t) if type(t) == "table" then for k, v in pairs(t) do macros[k] = v end end end
            local m = pmRaw.macros or {}
            merge(m.base)
            if osName ~= "windows" then merge(m.posix) end
            if type(m.os) == "table" then merge(m.os[osName]) end
            if type(m.bits) == "table" then merge(m.bits[bits]) end
            if not (ctx.active_features and ctx.active_features["no-ipv6"] == true) then
                macros.USE_IPV6 = 1
            end
            macros.OS = string.format('"%s-unknown-%s"', arch, osName)
            macros.CURL_OS = macros.OS

            local pubCurlDir = util.join(ctx.prefix, "include", "curl")
            local privDir = util.join(ctx.prefix, meta.internal_inc_subdir)
            local cliPrivDir = util.join(ctx.prefix, meta.cli_internal_inc_subdir)
            vfs.mkdirs(pubCurlDir); vfs.mkdirs(privDir); vfs.mkdirs(cliPrivDir)
            local lines = { "#ifndef " .. meta.config_guard, "#define " .. meta.config_guard }
            local ks = {}
            for k in pairs(macros) do ks[#ks + 1] = k end
            table.sort(ks)
            for _, k in ipairs(ks) do lines[#lines + 1] = "#define " .. k .. " " .. tostring(macros[k]) end
            lines[#lines + 1] = "#endif\n"
            vfs.write(util.join(privDir, "curl_config.h"), table.concat(lines, "\n"))
            vfs.write(util.join(pubCurlDir, "curl.h"), "/* formal curl.h " .. ver .. " */\n")
            vfs.write(util.join(privDir, "urldata.h"), "/* formal ABI-invariant urldata.h */\n")
            vfs.write(util.join(cliPrivDir, "tool_setup.h"), "/* formal CLI tool_setup.h */\n")
            local pcDir = util.join(ctx.prefix, "lib", "pkgconfig")
            local cmDir = util.join(ctx.prefix, "lib", "cmake", meta.config_cmake_package)
            vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            vfs.write(util.join(pcDir, meta.config_pc_name .. ".pc"), "Name: " .. meta.config_pc_name .. "\nVersion: " .. ver .. "\n")
            vfs.write(util.join(cmDir, meta.config_cmake_package .. "Config.cmake"), "# formal " .. meta.config_cmake_target .. "\n")
            ctx.intent.record("config_render", ctx.name, {
                version = ver, os = osName, arch = arch,
                macro_count = #ks, urldata_patches = #(cat.urldata_patches or {}),
            }, "ok")
            return {
                includes = { util.join(fprefix, "include") },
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
            local spec = assert(cat.atoms and cat.atoms[atomName], "curl/_common: unknown atom '" .. tostring(atomName) .. "' in atoms.yaml")

            local recipe = ctx.use(meta.plugin_deps.recipe)
            local atomic = recipe.atomic
            local tc = ctx.use(meta.plugin_deps.toolchain)
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or meta.version)
            atomic.check_version_range(ctx.name, ver, meta.version_min, meta.version_max)

            local cfgDep = assert(ctx.dep(meta.config_port), "missing " .. meta.config_port)
            local srcDir = recipe.acquire_source(ctx)
            local af = ctx.active_features or {}

            local privInc = util.join(cfgDep.prefix, meta.internal_inc_subdir)
            local pubInc = util.join(cfgDep.prefix, "include")
            local incDirs = { privInc, pubInc }
            if spec.kind == "cli" then
                incDirs[#incDirs + 1] = util.join(cfgDep.prefix, meta.cli_internal_inc_subdir)
                if fs.isdir(util.join(srcDir, "src")) then
                    incDirs[#incDirs + 1] = util.join(srcDir, "src")
                end
            else
                if fs.isdir(util.join(srcDir, "lib")) then
                    incDirs[#incDirs + 1] = util.join(srcDir, "lib")
                end
            end

            local defs = { "HAVE_CONFIG_H" }
            if spec.kind ~= "cli" then
                defs[#defs + 1] = "BUILDING_LIBCURL"
                if prof.os == "windows" then
                    defs[#defs + 1] = "CURL_STATICLIB"
                end
            end
            if af["no-ipv6"] == true then defs[#defs + 1] = "USE_IPV6=0" end
            append_all(defs, spec.extra_defines)

            -- Feature-scoped defines declared in atoms.yaml
            for featName, featDefs in pairs(spec.feature_defines or {}) do
                if af[featName] == true then
                    append_all(defs, featDefs)
                end
            end

            -- External third-party dep bindings ONLY for deps explicitly attached to this atom
            local extById = index_ext_deps(cat)
            local hasKrb5, hasLdap = false, false
            for _, bind in ipairs(spec.dep_binds or {}) do
                local extDesc = assert(extById[bind.ext], "curl/_common: unknown ext dep '" .. tostring(bind.ext) .. "'")
                local dep = resolve_ext_dep(ctx, extDesc)
                if dep then
                    if bind.ext == "krb5" then hasKrb5 = true end
                    if bind.ext == "openldap" then hasLdap = true end
                    append_all(defs, bind.defines)
                    local inc = first_inc(dep)
                    if inc then incDirs[#incDirs + 1] = inc end
                end
            end

            -- Explicitly guard unrequested host LDAP/Kerberos headers
            if not hasLdap and spec.kind ~= "cli" then
                defs[#defs + 1] = "CURL_DISABLE_LDAP=1"
                defs[#defs + 1] = "CURL_DISABLE_LDAPS=1"
            end
            if not hasKrb5 and prof.os ~= "windows" and spec.kind ~= "cli" then
                defs[#defs + 1] = "CURL_DISABLE_KERBEROS_AUTH=1"
                defs[#defs + 1] = "CURL_DISABLE_NEGOTIATE_AUTH=1"
            end

            -- Resolve source files + optional OS-conditional sources + declarative §7.0.4 patches
            local shouldPatch = (spec.patch_rule ~= nil)
                and (spec.patch_when_feature == nil or af[spec.patch_when_feature] == true)
            local patchRules = shouldPatch and assert(cat.patch_rules[spec.patch_rule], "missing patch_rule " .. tostring(spec.patch_rule)) or nil
            local perFileRules = spec.patch_file_rules or {}

            local rawSrcs = {}
            append_all(rawSrcs, spec.sources)
            if type(spec.os_sources) == "table" then
                if prof.os == "windows" then
                    append_all(rawSrcs, spec.os_sources.windows)
                elseif prof.os == "macos" then
                    append_all(rawSrcs, spec.os_sources.macos)
                    append_all(rawSrcs, spec.os_sources.posix)
                else
                    append_all(rawSrcs, spec.os_sources.posix)
                end
            end

            local sources = {}
            for _, rel in ipairs(rawSrcs) do
                local subDir = rel:match("^lib/(.+)/[^/]+$")
                if subDir then
                    incDirs[#incDirs + 1] = util.join(privInc, subDir)
                end
                local p = util.join(srcDir, rel)
                if not fs.isfile(p) and rel:match("^lib/") then
                    -- Transparent compatibility with curl 8.14+ lib/curlx/ layout
                    local alt = util.join(srcDir, "lib", "curlx", rel:sub(5))
                    if fs.isfile(alt) then p = alt end
                end
                assert(fs.isfile(p), "curl/" .. atomName .. ": missing upstream source " .. tostring(rel))
                local fileRuleName = perFileRules[rel]
                local activeRules = fileRuleName
                    and assert(cat.patch_rules[fileRuleName], "missing patch_rule " .. tostring(fileRuleName))
                    or patchRules
                if activeRules then
                    p = apply_source_patch(ctx, atomic, p, activeRules, atomName)
                end
                sources[#sources + 1] = p
            end

            -- Optional declarative generated C files (e.g. curlx_* dual-symbol aliases, default allocator hooks)
            if type(spec.extra_c_files) == "table" and #spec.extra_c_files > 0 then
                local genDir = util.join(ctx.build_dir, "atom-gen", atomName)
                fs.mkdirs(genDir)
                for _, gf in ipairs(spec.extra_c_files) do
                    local gp = util.join(genDir, gf.name)
                    fs.write(gp, gf.content)
                    sources[#sources + 1] = gp
                end
            end

            local ownInc = util.join(ctx.prefix, "include")
            fs.mkdirs(ownInc)
            if type(spec.standalone_header) == "table" and spec.standalone_header.rel_path and spec.standalone_header.content then
                local hdrDst = util.join(ctx.prefix, spec.standalone_header.rel_path)
                fs.mkdirs(util.dirname(hdrDst))
                fs.write(hdrDst, spec.standalone_header.content)
            end

            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = util.uniq(incDirs),
                defines = util.uniq(defs),
            })

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, meta.soversion, prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("curl atomic unit: " .. atomName),
                version = ver,
                libs = { "-l" .. spec.lib_name },
            })
            local retIncs = (type(spec.standalone_header) == "table") and { ownInc, pubInc } or { pubInc }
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
            local spec = assert(cat.atoms and cat.atoms[atomName], "formal curl/_common: unknown atom '" .. tostring(atomName) .. "'")
            local ver = tostring(ctx.version or meta.version)
            local fprefix = ctx.final_prefix or ctx.prefix
            formal_fetch_if_source(ctx)

            local cfgDep = assert(ctx.dep(meta.config_port), "formal curl/" .. atomName .. ": missing " .. meta.config_port)
            local pubInc = (type(cfgDep.includes) == "table" and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
            local stageLib = util.join(ctx.prefix, "lib")
            local pcDir = util.join(stageLib, "pkgconfig")
            local cmDir = util.join(stageLib, "cmake", spec.cmake_package)
            vfs.mkdirs(stageLib); vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            if type(spec.standalone_header) == "table" and spec.standalone_header.rel_path then
                local hdrDst = util.join(ctx.prefix, spec.standalone_header.rel_path)
                vfs.mkdirs(util.dirname(hdrDst))
                vfs.write(hdrDst, "/* formal standalone header */\n")
            end
            local isWin = ((ctx.target_facts and ctx.target_facts.os) == "windows")
            local archiveFile = isWin and (spec.lib_name .. ".lib") or ("lib" .. spec.lib_name .. ".a")
            vfs.write(util.join(stageLib, archiveFile), "!<arch>\n# formal " .. spec.lib_name .. " " .. ver .. "\n")
            vfs.write(util.join(pcDir, spec.pc_name .. ".pc"), "Name: " .. spec.pc_name .. "\nVersion: " .. ver .. "\nLibs: -L${libdir} -l" .. spec.lib_name .. "\n")
            vfs.write(util.join(cmDir, spec.cmake_package .. "Config.cmake"), "# formal " .. spec.cmake_target .. "\n")
            ctx.intent.record("compile_atom", ctx.name, {
                atom = atomName,
                kind = spec.kind,
                lib_name = spec.lib_name,
                sources = spec.sources,
                source_count = #(spec.sources or {}),
                patch_rule = spec.patch_rule,
            }, "ok")
            local retIncs = (type(spec.standalone_header) == "table")
                and { util.join(fprefix, "include"), pubInc } or { pubInc }
            return {
                linkage = "static",
                includes = retIncs,
                libdirs = { util.join(fprefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.libcurl()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local cat = load_catalog(ctx)
            local meta = cat.meta
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use(meta.plugin_deps.recipe).install_channel(ctx)
            end

            local fs = ctx.fs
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
            local privInc = util.join(cfgDep.prefix, meta.internal_inc_subdir)
            local pubInc = util.join(cfgDep.prefix, "include")

            local glueIncDirs = { privInc, pubInc, util.join(srcDir, "lib"), util.join(srcDir, "include") }
            local glueDefs = { "HAVE_CONFIG_H", "BUILDING_LIBCURL" }
            if (not isShared) and prof.os == "windows" then glueDefs[#glueDefs + 1] = "CURL_STATICLIB" end
            if af["no-websockets"] == true then glueDefs[#glueDefs + 1] = "CURL_DISABLE_WEBSOCKETS=1" end
            if af["no-ipv6"] == true then glueDefs[#glueDefs + 1] = "USE_IPV6=0" end

            local extLibs, rpathDeps, findDeps, linkTargets, pcReqs = {}, {}, {}, {}, {}
            local activeExt = {}
            for _, extDesc in ipairs(cat.external_deps or {}) do
                local dep = resolve_ext_dep(ctx, extDesc)
                if dep then
                    activeExt[extDesc.id] = true
                    append_all(glueDefs, extDesc.glue_defines)
                    local p = assert(atomic.find_dep_lib(dep, extDesc.libs, { fs = ctx.fs }),
                        "curl/libcurl: missing library for " .. tostring(dep.name or extDesc.cmake_package))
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

            if not activeExt.openldap then
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_LDAP=1"
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_LDAPS=1"
            end
            if not activeExt.krb5 and prof.os ~= "windows" then
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_KERBEROS_AUTH=1"
                glueDefs[#glueDefs + 1] = "CURL_DISABLE_NEGOTIATE_AUTH=1"
            end
            if af["http3-openssl"] == true then
                glueDefs[#glueDefs + 1] = "USE_OPENSSL_QUIC"
            end

            -- Patch lib/url.c and lib/version.c to strip handlers & advertised names for disabled protocol atoms
            local urlSrc = util.join(srcDir, "lib", "url.c")
            local verSrc = util.join(srcDir, "lib", "version.c")
            local urlPatchRules, verPatchRules = {}, {}
            for _, ph in ipairs(cat.proto_handlers or {}) do
                local present = (ctx.dep(meta.port_prefix .. "/" .. ph.atom) ~= nil)
                if not present and ph.alt_atom then
                    present = (ctx.dep(meta.port_prefix .. "/" .. ph.alt_atom) ~= nil)
                end
                if not present and type(ph.alt_atoms) == "table" then
                    for _, aa in ipairs(ph.alt_atoms) do
                        if ctx.dep(meta.port_prefix .. "/" .. aa) ~= nil then present = true; break end
                    end
                end
                if not present then
                    for _, sym in ipairs(ph.syms or {}) do
                        urlPatchRules[#urlPatchRules + 1] = {
                            desc = "omit disabled protocol handler " .. sym,
                            find = sym,
                            replace = "NULL, /* gcpkg: " .. ph.atom .. " disabled */",
                            min_matches = 1,
                            max_matches = 1,
                        }
                    end
                    for _, vn in ipairs(ph.version_names or {}) do
                        verPatchRules[#verPatchRules + 1] = {
                            desc = "omit disabled protocol name " .. vn,
                            find = vn,
                            replace = "/* gcpkg: " .. ph.atom .. " disabled */",
                            min_matches = 1,
                            max_matches = 1,
                        }
                    end
                end
            end
            if #urlPatchRules > 0 then
                urlSrc = apply_source_patch(ctx, atomic, urlSrc, urlPatchRules, "libcurl_url")
            end
            if #verPatchRules > 0 then
                verSrc = apply_source_patch(ctx, atomic, verSrc, verPatchRules, "libcurl_ver")
            end

            -- Generate thin-assembly content-encoding registry (decouples encoding from zlib/zstd/brotli!)
            local glueGenDir = util.join(ctx.build_dir, "glue-gen")
            fs.mkdirs(glueGenDir)
            local encLines = {
                '#include "curl_setup.h"',
                '#include "urldata.h"',
                '#include "sendf.h"',
                'extern const struct Curl_cwtype Curl_identity_encoding;',
            }
            local encEntries = { "  &Curl_identity_encoding," }
            for _, reg in ipairs(cat.encoding_registry or {}) do
                if ctx.dep(meta.port_prefix .. "/" .. reg.atom) then
                    for _, sym in ipairs(reg.symbols or {}) do
                        encLines[#encLines + 1] = "extern const struct Curl_cwtype " .. sym .. ";"
                        encEntries[#encEntries + 1] = "  &" .. sym .. ","
                    end
                end
            end
            encLines[#encLines + 1] = "const struct Curl_cwtype * const Curl_general_unencoders[] = {"
            append_all(encLines, encEntries)
            encLines[#encLines + 1] = "  NULL"
            encLines[#encLines + 1] = "};"
            local encRegPath = util.join(glueGenDir, "gcpkg_encoding_reg.c")
            fs.write(encRegPath, table.concat(encLines, "\n") .. "\n")

            local glueSources = { encRegPath }
            if not ctx.dep(meta.port_prefix .. "/proto-ws") then
                local wsStub = util.join(glueGenDir, "gcpkg_ws_stub.c")
                fs.write(wsStub, table.concat({
                    '#include "curl_setup.h"',
                    '#include "urldata.h"',
                    '#include "dynbuf.h"',
                    '#undef Curl_ws_request',
                    '#undef Curl_ws_accept',
                    'CURLcode Curl_ws_request(struct Curl_easy *data, struct dynbuf *req) { (void)data; (void)req; return CURLE_UNSUPPORTED_PROTOCOL; }',
                    'CURLcode Curl_ws_accept(struct Curl_easy *data, const char *mem, size_t len) { (void)data; (void)mem; (void)len; return CURLE_UNSUPPORTED_PROTOCOL; }',
                    '',
                }, "\n"))
                glueSources[#glueSources + 1] = wsStub
            end
            for _, rel in ipairs(meta.glue_sources or {}) do
                if rel == "lib/url.c" then
                    glueSources[#glueSources + 1] = urlSrc
                elseif rel == "lib/version.c" then
                    glueSources[#glueSources + 1] = verSrc
                else
                    glueSources[#glueSources + 1] = util.join(srcDir, rel)
                end
            end

            -- Generate thin-assembly vtls backend registry whenever any vtls-* backend atom is linked
            local tlsSyms = {}
            for _, treg in ipairs(cat.vtls_registry or {}) do
                if ctx.dep(meta.port_prefix .. "/" .. treg.atom) then
                    tlsSyms[#tlsSyms + 1] = treg.symbol
                    append_all(glueDefs, treg.defines)
                end
            end
            if #tlsSyms > 0 then
                glueDefs[#glueDefs + 1] = "CURL_WITH_MULTI_SSL"
                local tlsLines = { '#include "curl_setup.h"', '#include "urldata.h"', '#include "vtls/vtls_int.h"' }
                for _, sym in ipairs(tlsSyms) do
                    tlsLines[#tlsLines + 1] = "extern const struct Curl_ssl " .. sym .. ";"
                end
                tlsLines[#tlsLines + 1] = "const struct Curl_ssl *Curl_gcpkg_ssl_backends[] = {"
                for _, sym in ipairs(tlsSyms) do
                    tlsLines[#tlsLines + 1] = "  &" .. sym .. ","
                end
                tlsLines[#tlsLines + 1] = "  NULL"
                tlsLines[#tlsLines + 1] = "};"
                local tlsRegPath = util.join(glueGenDir, "gcpkg_vtls_reg.c")
                fs.write(tlsRegPath, table.concat(tlsLines, "\n") .. "\n")
                glueSources[#glueSources + 1] = tlsRegPath
            end

            local atomArchives = {}
            for _, atomName in ipairs(cat.libcurl_atoms_order or {}) do
                local dm = ctx.dep(meta.port_prefix .. "/" .. atomName)
                if dm then
                    local spec = cat.atoms[atomName]
                    atomArchives[#atomArchives + 1] = assert(
                        atomic.find_dep_lib(dm, { spec.lib_name }, { static_only = true, fs = ctx.fs }),
                        "missing archive for " .. meta.port_prefix .. "/" .. atomName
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
                atom_archives = atomArchives,
                glue_sources = glueSources,
                include_dirs = util.uniq(glueIncDirs),
                defines = util.uniq(glueDefs),
                link_libs = allLinkLibs,
                dep_keys = util.uniq(rpathDeps),
            })
            local names = atomic.shared_lib_names(meta.lib_name, ver, sover, prof.os)

            local dstPub = util.join(ctx.prefix, "include", "curl")
            local srcPub = util.join(cfgDep.prefix, "include", "curl")
            fs.mkdirs(dstPub)
            for _, rel in ipairs(fs.walk_files(srcPub) or {}) do
                if rel:match("%.h$") then fs.copy(util.join(srcPub, rel), util.join(dstPub, rel)) end
            end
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
                find_deps = findDeps,
                link_libraries = fullLinkTargets,
                compile_definitions = isShared and {} or { "CURL_STATICLIB" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = meta.pc_name,
                file = meta.pc_name,
                description = "Library to transfer files with URLs (thin-assembled from zero-bucket atoms)",
                version = ver,
                requires_private = util.uniq(pcReqs),
                libs = { "-l" .. meta.lib_name },
                cflags = isShared and {} or { "-DCURL_STATICLIB" },
                libs_private = libsPrivate,
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { meta.lib_name },
                defines = isShared and {} or { "CURL_STATICLIB" },
                binaries = {},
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
            local mode = tostring(ctx.mode or "source")
            local fprefix = ctx.final_prefix or ctx.prefix
            if mode ~= "source" and ctx.mode_def and ctx.mode_def.channel then
                local res = formal_handle_channel(ctx, meta.pc_name, false, ver)
                res.cmake_package = meta.cmake_package
                res.cmake_target = meta.cmake_target
                res.pc_name = meta.pc_name
                return res
            end
            formal_fetch_if_source(ctx)
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            local cfgDep = assert(ctx.dep(meta.config_port), "formal curl/libcurl: missing " .. meta.config_port)
            local linkedAtoms = {}
            for _, atomName in ipairs(cat.libcurl_atoms_order or {}) do
                if ctx.dep(meta.port_prefix .. "/" .. atomName) then
                    linkedAtoms[#linkedAtoms + 1] = atomName
                end
            end
            local stageInc = util.join(ctx.prefix, "include")
            local stageLib = util.join(ctx.prefix, "lib")
            local pcDir = util.join(stageLib, "pkgconfig")
            local cmDir = util.join(stageLib, "cmake", meta.cmake_package)
            vfs.mkdirs(util.join(stageInc, "curl")); vfs.mkdirs(stageLib); vfs.mkdirs(pcDir); vfs.mkdirs(cmDir)
            vfs.write(util.join(stageInc, "curl", "curl.h"), "/* formal libcurl header " .. ver .. " */\n")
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
                version = ver, shared = isShared, glue_count = #(meta.glue_sources or {}),
                atom_count = #linkedAtoms, cfg_prefix = cfgDep.prefix,
            }, "ok")
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(fprefix, "include") },
                libdirs = { util.join(fprefix, "lib") },
                libs = { meta.lib_name },
                defines = isShared and {} or { "CURL_STATICLIB" },
                binaries = {},
                cmake_package = meta.cmake_package,
                cmake_target = meta.cmake_target,
                pc_name = meta.pc_name,
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local cat = load_catalog(ctx)
            local meta = cat.meta
            if ctx.mode == "external" then
                return ctx.use(meta.plugin_deps.external).bind_external(ctx, ctx.mode_def.probe or {})
            end
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use(meta.plugin_deps.recipe).install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use(meta.plugin_deps.recipe)
            local atomic = recipe.atomic
            local tc = ctx.use(meta.plugin_deps.toolchain)
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or meta.version)
            atomic.check_version_range(ctx.name, ver, meta.version_min, meta.version_max)

            local cfgDep = assert(ctx.dep(meta.config_port), "missing " .. meta.config_port)
            local libDep = assert(ctx.dep(meta.libcurl_port), "missing " .. meta.libcurl_port)
            local srcDir = recipe.acquire_source(ctx)
            local cliSrcs = {}
            for _, rel in ipairs(meta.cli_sources or {}) do
                local sp = util.join(srcDir, rel)
                assert(fs.isfile(sp), "curl/cli: missing source " .. tostring(rel))
                cliSrcs[#cliSrcs + 1] = sp
            end

            local linkLibs, rpathDeps = {}, {}
            -- 1. Shared base/curlx static archives (zero duplicate compilation of lib/*.c!)
            for _, aname in ipairs(meta.cli_shared_atoms or {}) do
                local dm = ctx.dep(meta.port_prefix .. "/" .. aname)
                if dm then
                    local spec = cat.atoms[aname]
                    linkLibs[#linkLibs + 1] = assert(
                        atomic.find_dep_lib(dm, { spec.lib_name }, { static_only = true, fs = ctx.fs }),
                        "curl/cli: missing shared archive for " .. aname
                    )
                end
            end
            -- 2. libcurl + transitive runtime link closure
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(libDep, { meta.lib_name }, { fs = ctx.fs }), "curl/cli: missing libcurl")
            if libDep.scope ~= "system" and libDep.key then rpathDeps[#rpathDeps + 1] = libDep.key end
            for _, dm in ipairs(atomic.collect_link_closure(ctx, { libDep })) do
                if dm.key ~= libDep.key and dm.exports_link_artifacts ~= false and #(dm.libs or {}) > 0 then
                    local lp = atomic.find_dep_lib(dm, dm.libs, { fs = ctx.fs })
                    if lp then linkLibs[#linkLibs + 1] = lp end
                    if dm.scope ~= "system" and dm.key then rpathDeps[#rpathDeps + 1] = dm.key end
                end
            end
            append_all(linkLibs, resolve_sys_libs(meta.cli_sys_libs, prof))

            local defs = { "HAVE_CONFIG_H" }
            if libDep.linkage ~= "shared" and prof.os == "windows" then defs[#defs + 1] = "CURL_STATICLIB" end

            atomic.build_atomic_exe(ctx, {
                exe_name = meta.exe_name,
                version = ver,
                sources = cliSrcs,
                include_dirs = {
                    util.join(cfgDep.prefix, meta.internal_inc_subdir),
                    util.join(cfgDep.prefix, meta.cli_internal_inc_subdir),
                    util.join(cfgDep.prefix, "include"),
                    util.join(srcDir, "src"),
                },
                defines = defs,
                link_libs = linkLibs,
                dep_keys = util.uniq(rpathDeps),
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
        formal_install = function(ctx)
            local vfs = ctx.fs
            local cat = load_catalog(ctx)
            local meta = cat.meta
            local ver = tostring(ctx.version or meta.version)
            local mode = tostring(ctx.mode or "source")
            local fprefix = ctx.final_prefix or ctx.prefix
            local isWin = ((ctx.target_facts and ctx.target_facts.os) == "windows")
            local exeName = isWin and (meta.exe_name .. ".exe") or meta.exe_name
            local stageBin = util.join(ctx.prefix, "bin")
            local finalBin = util.join(fprefix, "bin")
            vfs.mkdirs(stageBin)

            if mode == "external" then
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_EXTERNAL_TOOL_MISSING: virtual external " .. meta.exe_name .. " binary missing on host")
                end
                ctx.intent.record("probe_external", ctx.name, { binary = meta.exe_name, resolved = "/__gcpkg_sim__/bin/" .. meta.exe_name }, "ok")
                vfs.write(util.join(stageBin, exeName), "#!/bin/sh\nexec '/__gcpkg_sim__/bin/" .. meta.exe_name .. "' \"$@\"\n")
                return {
                    scope = "system",
                    portable = false,
                    binaries = { finalBin },
                    bin_map = { [meta.exe_name] = util.join(finalBin, exeName) },
                    exports_link_artifacts = false,
                }
            end
            if mode ~= "source" and ctx.mode_def and ctx.mode_def.channel then
                return formal_handle_channel(ctx, meta.exe_name, true, ver)
            end

            formal_fetch_if_source(ctx)
            assert(ctx.dep(meta.config_port), "formal curl/cli: missing " .. meta.config_port)
            assert(ctx.dep(meta.libcurl_port), "formal curl/cli: missing " .. meta.libcurl_port)
            local cliCount = #(meta.cli_sources or {})
            vfs.write(util.join(stageBin, exeName), "FORMAL-CLI-" .. ver .. "\n")
            ctx.intent.record("build_cli", ctx.name, {
                exe = exeName, version = ver, cli_sources = cliCount,
            }, "ok")
            return {
                binaries = { finalBin },
                bin_map = { [meta.exe_name] = util.join(finalBin, exeName) },
                exports_link_artifacts = false,
            }
        end,
    }
end

return M
