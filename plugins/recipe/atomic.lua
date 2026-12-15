-- Lightweight Atomic Build Toolbox (`plugins/recipe/atomic.lua`)
-- (Boundaries #48, #49, #67: zero monolith configure, layered platform_macros.yaml inheritance,
-- pure relative Config.cmake with IMPORTED_SONAME & global guard, relocatable `.pc` via `${pcfiledir}/../..`).
local util = require("gcpkg.util")
local versionMod = require("gcpkg.version")
local log = require("gcpkg.log")

return function(scope, tc)
    local fs = scope:fs()
    local M = {}

    function M.assert_supported_recipe(spec)
        if type(spec) ~= "table" then
            error("E_RECIPE_PARSE_UNSUPPORTED: atomic recipe spec must be a Lua table")
        end
        if spec.recipe_schema ~= nil and tonumber(spec.recipe_schema) ~= 1 and tonumber(spec.recipe_schema) ~= 2 then
            error("E_RECIPE_PARSE_UNSUPPORTED: unsupported atomic recipe_schema=" .. tostring(spec.recipe_schema))
        end
        return true
    end

    function M.parse_semver(s)
        if not s then return nil end
        local clean = tostring(s):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^[vV]", "")
        local maj, min, pat = clean:match("^(%d+)%.(%d+)%.(%d+)")
        if maj then
            return { version = maj .. "." .. min .. "." .. pat, major = tonumber(maj), minor = tonumber(min), patch = tonumber(pat), soversion = maj .. "." .. min }
        end
        maj, min = clean:match("^(%d+)%.(%d+)")
        if maj then
            return { version = maj .. "." .. min .. ".0", major = tonumber(maj), minor = tonumber(min), patch = 0, soversion = maj .. "." .. min }
        end
        return nil
    end

    function M.version_ge(v, target) return versionMod.compare(v, target) >= 0 end
    function M.version_lt(v, target) return versionMod.compare(v, target) < 0 end

    function M.check_version_range(portName, version, minVer, maxVer, opts)
        opts = opts or {}
        local ok = true
        if minVer and versionMod.compare(version, minVer) < 0 then ok = false end
        if maxVer and versionMod.compare(version, maxVer) > 0 then ok = false end
        if not ok then
            local msg = string.format(
                "gcpkg: %s: version %s is outside tested atomic recipe range [%s .. %s]",
                tostring(portName), tostring(version), tostring(minVer or "*"), tostring(maxVer or "*")
            )
            if opts.strict then error(msg) end
            log.warn(msg)
        end
        return ok
    end

    function M.detect_version(srcDir, fallback, opts)
        opts = opts or {}
        local ver, sover
        if opts.file and (opts.patterns or opts.sover_patterns) then
            local p = util.join(srcDir, opts.file)
            local txt = fs.isfile(p) and (fs.read(p) or "") or ""
            for _, pat in ipairs(opts.patterns or {}) do
                local m = txt:match(pat)
                if m then ver = m; break end
            end
            for _, pat in ipairs(opts.sover_patterns or {}) do
                local m = txt:match(pat)
                if m then sover = m; break end
            end
        end
        if not ver then
            for _, fn in ipairs({ "VERSION", "VERSION.txt" }) do
                local p = util.join(srcDir, fn)
                if fs.isfile(p) then
                    local parsed = M.parse_semver((fs.read(p) or ""):match("([^\r\n]+)"))
                    if parsed then ver = parsed.version; break end
                end
            end
        end
        if not ver then
            for _, impl in ipairs((scope.use_all and scope:use_all("@build-system")) or {}) do
                if type(impl) == "table" and type(impl.detect_version) == "function" then
                    local okV, v = pcall(impl.detect_version, srcDir)
                    if okV and type(v) == "string" and v ~= "" then ver = v; break end
                end
            end
        end
        local parsed = M.parse_semver(ver) or M.parse_semver(fallback) or {
            version = tostring(fallback or "0.0.0"), major = 0, minor = 0, patch = 0, soversion = "0",
        }
        if sover then parsed.soversion = sover end
        return parsed
    end

    -- Boundary #67: Dual-schema layered trait-inherited platform macro merger!
    -- Supports BOTH:
    --   1. Layer-first: `base` -> `posix` -> `kernel:<k>` -> `os:<os>` -> `libc:<c>` -> `bits:<n>` -> `endian:<e>` -> `family:<f>` -> `arch:<a>` -> `arch_abi:<abi>`
    --   2. Macro-first: `<MACRO>: { default: ..., posix: ..., kernel: {...}, os: {...}, libc: {...}, bits: {...}, endian: {...}, family: {...}, arch: {...}, arch_abi: {...} }`
    function M.resolve_platform_macros(tableDef, prof, extra)
        tableDef = tableDef or {}
        prof = prof or tc.target_profile()
        local LAYER_KEYS = {
            base = true, posix = true, kernel = true, os = true, libc = true,
            bits = true, endian = true, family = true, arch = true, arch_abi = true,
        }
        if type(tableDef.macros) == "table" and tableDef.base == nil and tableDef.os == nil then
            tableDef = tableDef.macros
        end
        local isMacroFirst = false
        for k in pairs(tableDef) do
            if not LAYER_KEYS[k] then
                isMacroFirst = true
                break
            end
        end
        local out = {}
        local function set_macro(k, v)
            if v == false or v == "__undef__" then
                out[k] = false
            elseif v ~= nil then
                out[k] = v
            end
        end
        local function apply(layer)
            if type(layer) ~= "table" then return end
            for k, v in pairs(layer) do set_macro(k, v) end
        end
        local archAbi = prof.facts and prof.facts.arch_abi
        if isMacroFirst then
            for macroName, rule in pairs(tableDef) do
                if type(rule) ~= "table" then
                    set_macro(macroName, rule)
                else
                    local val = nil
                    local function pick(v)
                        if v ~= nil then val = v end
                    end
                    pick(rule.default)
                    if prof.posix then pick(rule.posix) end
                    if prof.kernel and type(rule.kernel) == "table" then pick(rule.kernel[prof.kernel]) end
                    if prof.os and type(rule.os) == "table" then pick(rule.os[prof.os]) end
                    if prof.libc and type(rule.libc) == "table" then pick(rule.libc[prof.libc]) end
                    if prof.bits and type(rule.bits) == "table" then
                        local bv = rule.bits[tostring(prof.bits)]
                        if bv == nil then bv = rule.bits[prof.bits] end
                        pick(bv)
                    end
                    if prof.endian and type(rule.endian) == "table" then pick(rule.endian[prof.endian]) end
                    if prof.family and type(rule.family) == "table" then pick(rule.family[prof.family]) end
                    if prof.arch and type(rule.arch) == "table" then pick(rule.arch[prof.arch]) end
                    if archAbi and type(rule.arch_abi) == "table" then pick(rule.arch_abi[archAbi]) end
                    set_macro(macroName, val)
                end
            end
        else
            apply(tableDef.base)
            if prof.posix then apply(tableDef.posix) end
            if prof.kernel and tableDef.kernel then apply(tableDef.kernel[prof.kernel]) end
            if prof.os and tableDef.os then apply(tableDef.os[prof.os]) end
            if prof.libc and tableDef.libc then apply(tableDef.libc[prof.libc]) end
            if prof.bits and tableDef.bits then
                apply(tableDef.bits[tostring(prof.bits)] or tableDef.bits[prof.bits])
            end
            if prof.endian and tableDef.endian then apply(tableDef.endian[prof.endian]) end
            if prof.family and tableDef.family then apply(tableDef.family[prof.family]) end
            if prof.arch and tableDef.arch then apply(tableDef.arch[prof.arch]) end
            if archAbi and tableDef.arch_abi then apply(tableDef.arch_abi[archAbi]) end
        end
        apply(extra)
        return out
    end

    -- Render a C `config.h` either from a macro map or by expanding a `.in` template (`#cmakedefine` / `#undef` / `@VAR@`).
    function M.render_config_h(opts)
        opts = opts or {}
        local macros = opts.macros or {}
        local outPath = assert(opts.output, "atomic.render_config_h: missing output")
        fs.mkdirs(util.dirname(outPath))
        local text
        if opts.template and fs.isfile(opts.template) then
            local raw = fs.read(opts.template) or ""
            local lines = {}
            for _, line in ipairs(util.split(raw, "\n")) do
                local cm01, name01 = line:match("^%s*#(cmakedefine01)%s+([%w_]+)")
                local cm, name, rest = line:match("^%s*#(cmakedefine)%s+([%w_]+)(.*)$")
                local unName = line:match("^%s*#%s*undef%s+([%w_]+)%s*$")
                if cm01 and name01 then
                    local v = macros[name01]
                    local truthy = (v ~= nil and v ~= false and v ~= 0 and v ~= "0" and v ~= "")
                    lines[#lines + 1] = "#define " .. name01 .. " " .. (truthy and "1" or "0")
                elseif cm and name then
                    local v = macros[name]
                    if v == nil or v == false or v == "" then
                        lines[#lines + 1] = "/* #undef " .. name .. " */"
                    else
                        local r = util.trim(rest or "")
                        if r ~= "" and r:find("@", 1, true) then
                            r = r:gsub("@([%w_]+)@", function(k)
                                local mv = macros[k]
                                if mv == nil or mv == false then return "" end
                                if mv == true then return "1" end
                                return tostring(mv)
                            end)
                            lines[#lines + 1] = "#define " .. name .. (r ~= "" and (" " .. r) or "")
                        elseif v == true then
                            lines[#lines + 1] = "#define " .. name .. (r ~= "" and (" " .. r) or " 1")
                        else
                            lines[#lines + 1] = "#define " .. name .. " " .. tostring(v)
                        end
                    end
                elseif unName and macros[unName] ~= nil then
                    local v = macros[unName]
                    if v == false then
                        lines[#lines + 1] = "/* #undef " .. unName .. " */"
                    elseif v == true then
                        lines[#lines + 1] = "#define " .. unName .. " 1"
                    else
                        lines[#lines + 1] = "#define " .. unName .. " " .. tostring(v)
                    end
                else
                    local sub = line:gsub("@([%w_]+)@", function(k)
                        local v = macros[k]
                        if v == nil or v == false then return "" end
                        if v == true then return "1" end
                        return tostring(v)
                    end)
                    lines[#lines + 1] = sub
                end
            end
            text = table.concat(lines, "\n") .. "\n"
        else
            local lines = { "/* Generated by gcpkg plugins/recipe/atomic — do not edit */" }
            if opts.guard then
                lines[#lines + 1] = "#ifndef " .. opts.guard
                lines[#lines + 1] = "#define " .. opts.guard
            end
            for _, k in ipairs(util.keys(macros)) do
                local v = macros[k]
                if v == false then
                    lines[#lines + 1] = "/* #undef " .. k .. " */"
                elseif v == true then
                    lines[#lines + 1] = "#define " .. k .. " 1"
                elseif v ~= nil then
                    lines[#lines + 1] = "#define " .. k .. " " .. tostring(v)
                end
            end
            if opts.guard then lines[#lines + 1] = "#endif /* " .. opts.guard .. " */" end
            text = table.concat(lines, "\n") .. "\n"
        end
        fs.write(outPath, text)
        return outPath
    end

    -- Pure relative `$ORIGIN` / `@loader_path` RPATH list for sibling store slots (Boundary #49).
    function M.rpath_for_deps(prof, depKeys)
        prof = prof or tc.target_profile()
        local isMac = (prof.os == "macos" or prof.os == "darwin")
        local base = isMac and "@loader_path" or "$ORIGIN"
        local out = { base }
        for _, key in ipairs(util.uniq(depKeys or {})) do
            if type(key) == "string" and key ~= "" then
                out[#out + 1] = base .. "/../../" .. key .. "/lib"
            end
        end
        return out
    end

    -- Boundary #49: Emit pure relocatable `<pkg>Config.cmake` + `<pkg>ConfigVersion.cmake`
    -- with global re-entry guard, ZERO absolute paths, and `IMPORTED_SONAME` for shared libraries!
    function M.write_cmake_config(opts)
        opts = opts or {}
        local prefix = assert(opts.prefix, "atomic.write_cmake_config: missing prefix")
        local pkg = assert(opts.package, "atomic.write_cmake_config: missing package")
        local target = assert(opts.target, "atomic.write_cmake_config: missing target")
        local version = tostring(opts.version or "0.1.0")
        local kind = opts.kind or "STATIC" -- STATIC | SHARED | INTERFACE
        local cmakeDir = util.join(prefix, "lib", "cmake", pkg)
        if opts.clean_dir ~= false and fs.isdir(cmakeDir) then
            -- Purge stale upstream `*Targets*.cmake` files that may embed absolute or staging paths.
            for _, fn in ipairs(fs.listdir(cmakeDir) or {}) do
                if fn:match("%.cmake$") then
                    pcall(fs.rm, util.join(cmakeDir, fn))
                end
            end
        end
        fs.mkdirs(cmakeDir)

        local guard = "_GCPKG_" .. pkg:upper():gsub("[^A-Z0-9]", "_") .. "_LOADED"
        local lines = {
            "get_property(_gcpkg_loaded GLOBAL PROPERTY " .. guard .. ")",
            "if(NOT _gcpkg_loaded)",
            "  set_property(GLOBAL PROPERTY " .. guard .. " TRUE)",
            "  get_filename_component(_IMPORT_PREFIX \"${CMAKE_CURRENT_LIST_FILE}\" PATH)",
            "  get_filename_component(_IMPORT_PREFIX \"${_IMPORT_PREFIX}\" PATH)",
            "  get_filename_component(_IMPORT_PREFIX \"${_IMPORT_PREFIX}\" PATH)",
            "  get_filename_component(_IMPORT_PREFIX \"${_IMPORT_PREFIX}\" PATH)",
        }
        -- Pure relative transitive find_package calls (NEVER embed host absolute paths!)
        for _, dep in ipairs(opts.find_deps or {}) do
            lines[#lines + 1] = string.format(
                "  if(NOT TARGET %s)\n    find_package(%s CONFIG REQUIRED PATHS \"${_IMPORT_PREFIX}/../%s/lib/cmake/%s\" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()",
                tostring(dep.target), tostring(dep.package), tostring(dep.key), tostring(dep.package))
        end
        if opts.artifact_key and opts.artifact_key ~= "" then
            lines[#lines + 1] = "  if(TARGET " .. target .. ")"
            lines[#lines + 1] = "    get_target_property(_gcpkg_existing_key " .. target .. " GCPKG_ARTIFACT_KEY)"
            lines[#lines + 1] = '    if(_gcpkg_existing_key AND NOT _gcpkg_existing_key STREQUAL "' .. tostring(opts.artifact_key) .. '")'
            lines[#lines + 1] = '      message(FATAL_ERROR "E_DIAMOND_VARIANT_CONFLICT: target ' .. target .. ' already bound to ${_gcpkg_existing_key}, cannot rebind to ' .. tostring(opts.artifact_key) .. '")'
            lines[#lines + 1] = "    endif()"
            lines[#lines + 1] = "  endif()"
        end
        lines[#lines + 1] = "  if(NOT TARGET " .. target .. ")"
        -- `IMPORTED GLOBAL` is required so downstream `add_library(<alias> ALIAS <target>)` succeeds in CMake!
        lines[#lines + 1] = "    add_library(" .. target .. " " .. kind .. " IMPORTED GLOBAL)"
        local props = { 'INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"' }
        if opts.artifact_key and opts.artifact_key ~= "" then
            props[#props + 1] = 'GCPKG_ARTIFACT_KEY "' .. tostring(opts.artifact_key) .. '"'
        end
        if opts.location then
            props[#props + 1] = 'IMPORTED_LOCATION "${_IMPORT_PREFIX}/' .. tostring(opts.location):gsub("^/+", "") .. '"'
        end
        if kind == "SHARED" and opts.soname and opts.soname ~= "" then
            props[#props + 1] = 'IMPORTED_SONAME "' .. tostring(opts.soname) .. '"'
        end
        if #(opts.link_libraries or {}) > 0 then
            props[#props + 1] = 'INTERFACE_LINK_LIBRARIES "' .. table.concat(opts.link_libraries, ";") .. '"'
        end
        if #(opts.compile_definitions or {}) > 0 then
            props[#props + 1] = 'INTERFACE_COMPILE_DEFINITIONS "' .. table.concat(opts.compile_definitions, ";") .. '"'
        end
        if #(opts.compile_features or {}) > 0 then
            props[#props + 1] = 'INTERFACE_COMPILE_FEATURES "' .. table.concat(opts.compile_features, ";") .. '"'
        end
        lines[#lines + 1] = "    set_target_properties(" .. target .. " PROPERTIES"
        for _, p in ipairs(props) do lines[#lines + 1] = "      " .. p end
        lines[#lines + 1] = "    )"
        lines[#lines + 1] = "  endif()"
        if opts.alias and opts.alias ~= target then
            lines[#lines + 1] = "  if(NOT TARGET " .. opts.alias .. ")"
            lines[#lines + 1] = "    add_library(" .. opts.alias .. " ALIAS " .. target .. ")"
            lines[#lines + 1] = "  endif()"
        end
        lines[#lines + 1] = "endif()"

        local cfgPath = util.join(cmakeDir, pkg .. "Config.cmake")
        fs.write(cfgPath, table.concat(lines, "\n") .. "\n")
        fs.write(util.join(cmakeDir, pkg .. "ConfigVersion.cmake"), string.format([[
set(PACKAGE_VERSION "%s")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]], version))
        return cfgPath
    end

    function M.shared_lib_names(libBase, ver, sover, targetOs)
        local osName = tostring(targetOs or (tc.target_profile() and tc.target_profile().os) or "linux")
        local sv = tostring(sover or "0")
        local fv = tostring(ver or sv)
        if osName == "macos" or osName == "darwin" then
            return {
                real = "lib" .. libBase .. "." .. sv .. ".dylib",
                soname = "lib" .. libBase .. "." .. sv .. ".dylib",
                link = "lib" .. libBase .. ".dylib",
                static = "lib" .. libBase .. ".a",
            }
        elseif osName == "windows" then
            return {
                real = libBase .. ".dll",
                soname = libBase .. ".dll",
                link = libBase .. ".lib",
                static = libBase .. ".lib",
            }
        else
            return {
                real = "lib" .. libBase .. ".so." .. fv,
                soname = "lib" .. libBase .. ".so." .. sv,
                link = "lib" .. libBase .. ".so",
                static = "lib" .. libBase .. ".a",
            }
        end
    end

    function M.write_pc(opts)
        if tc and tc.pkgconfig and type(tc.pkgconfig.write_pc) == "function" then
            return tc.pkgconfig.write_pc(opts)
        end
        opts = opts or {}
        local prefix = assert(opts.prefix, "atomic.write_pc: missing prefix")
        local name = assert(opts.name, "atomic.write_pc: missing name")
        local pcDir = util.join(prefix, "lib", "pkgconfig")
        fs.mkdirs(pcDir)
        local pcPath = util.join(pcDir, (opts.file or name) .. ".pc")
        local lines = {
            "prefix=${pcfiledir}/../..",
            "exec_prefix=${prefix}",
            "libdir=${exec_prefix}/lib",
            "includedir=${prefix}/include",
            "",
            "Name: " .. name,
            "Description: " .. tostring(opts.description or name),
            "Version: " .. tostring(opts.version or "0.0.0"),
        }
        if opts.requires and #opts.requires > 0 then
            lines[#lines + 1] = "Requires: " .. table.concat(opts.requires, " ")
        end
        if opts.requires_private and #opts.requires_private > 0 then
            lines[#lines + 1] = "Requires.private: " .. table.concat(opts.requires_private, " ")
        end
        lines[#lines + 1] = "Libs: -L${libdir} " .. table.concat(opts.libs or {}, " ")
        if opts.libs_private and #opts.libs_private > 0 then
            lines[#lines + 1] = "Libs.private: " .. table.concat(opts.libs_private, " ")
        end
        lines[#lines + 1] = "Cflags: -I${includedir}" .. (opts.cflags and #opts.cflags > 0 and (" " .. table.concat(opts.cflags, " ")) or "")
        fs.write(pcPath, table.concat(lines, "\n") .. "\n")
        return pcPath
    end
    M.write_pkgconfig = M.write_pc

    function M.collect_files(dir, includePats, excludePats)
        local out = {}
        local entries = fs.listdir(dir) or {}
        table.sort(entries)
        for _, name in ipairs(entries) do
            local matched = false
            for _, pat in ipairs(includePats or {}) do
                if name:match(pat) then matched = true; break end
            end
            if matched and excludePats then
                for _, pat in ipairs(excludePats) do
                    if name:match(pat) then matched = false; break end
                end
            end
            if matched then out[#out + 1] = util.join(dir, name) end
        end
        return out
    end

    function M.find_dep(ctx, name)
        if type(ctx.dep) == "function" then
            local hit = ctx.dep(name)
            if hit then return hit end
        end
        for _, dep in ipairs(ctx.deps and ctx.deps() or {}) do
            if dep.name == name or dep.key == name then return dep end
        end
        return nil
    end

    -- Merge toolchain environment with ctx.env preserving both PATH lists without duplicates.
    function M.merge_tc_env(ctxEnv, tcEnv)
        local out = util.merge(ctxEnv or {}, tcEnv or {})
        if ctxEnv and ctxEnv.PATH and ctxEnv.PATH ~= "" and tcEnv and tcEnv.PATH and tcEnv.PATH ~= "" then
            local sep = util.path_sep()
            local seen, merged = {}, {}
            for _, part in ipairs(util.split_path_list(tcEnv.PATH)) do
                if part ~= "" and not seen[part] then seen[part] = true; merged[#merged + 1] = part end
            end
            for _, part in ipairs(util.split_path_list(ctxEnv.PATH)) do
                if part ~= "" and not seen[part] then seen[part] = true; merged[#merged + 1] = part end
            end
            out.PATH = table.concat(merged, sep)
        end
        return out
    end

    -- Resolve exact library file path (static or shared) inside an installed dependency manifest.
    function M.find_dep_lib(dep, baseNames, opts)
        if not dep then return nil end
        opts = opts or {}
        local cfs = opts.fs or fs
        if type(baseNames) == "string" then baseNames = { baseNames } end
        local dirs = {}
        for _, d in ipairs(dep.libdirs or {}) do dirs[#dirs + 1] = d end
        if dep.prefix then
            dirs[#dirs + 1] = util.join(dep.prefix, "lib")
            dirs[#dirs + 1] = util.join(dep.prefix, "lib64")
        end
        local preferStatic = (opts.static_only == true) or (opts.prefer == "static")
        local preferShared = (not preferStatic) and (opts.prefer == "shared" or dep.linkage == "shared" or dep.scope == "system")
        local exts
        if opts.static_only then
            exts = { ".a", ".lib" }
        elseif preferShared then
            exts = { ".so", ".dylib", ".a", ".lib" }
        else
            exts = { ".a", ".lib", ".so", ".dylib" }
        end
        for _, d in ipairs(dirs) do
            for _, base in ipairs(baseNames or dep.libs or {}) do
                for _, ext in ipairs(exts) do
                    local p1 = util.join(d, "lib" .. base .. ext)
                    if cfs.isfile(p1) or cfs.is_symlink(p1) then return p1 end
                    local p2 = util.join(d, base .. ext)
                    if cfs.isfile(p2) or cfs.is_symlink(p2) then return p2 end
                end
            end
        end
        return nil
    end

    -- Collect ordered runtime/consume link closure starting from seed manifests.
    function M.collect_link_closure(ctx, seedDeps)
        local ordered, seen, allByKey = {}, {}, {}
        local depList = (type(ctx.deps) == "function") and ctx.deps() or {}
        for _, dm in ipairs(depList) do
            if dm and dm.key then allByKey[dm.key] = dm end
        end
        local function visit(dm)
            if not dm or not dm.key or seen[dm.key] then return end
            seen[dm.key] = true
            ordered[#ordered + 1] = dm
            for _, listKey in ipairs({ "runtime_deps", "consume_deps" }) do
                for _, rk in ipairs(dm[listKey] or {}) do
                    local k = type(rk) == "table" and (rk.output_key or rk.key) or rk
                    if k and allByKey[k] then visit(allByKey[k]) end
                end
            end
        end
        if type(seedDeps) == "table" and #seedDeps > 0 then
            for _, s in ipairs(seedDeps) do visit(s) end
        elseif type(seedDeps) == "table" and seedDeps.key then
            visit(seedDeps)
        else
            for _, dm in ipairs(depList) do
                if dm and dm.key and dm.exports_link_artifacts ~= false then visit(dm) end
            end
        end
        return ordered
    end

    -- Collect flattened compiler/linker flags (`includes`, `libdirs`, `libs`, `link_flags`, `dep_keys`)
    -- across the ordered link closure for atomic cc/cxx builds.
    function M.collect_dep_flags(ctx, seedDeps)
        local cfs = (type(ctx) == "table" and ctx.fs) or fs
        local includes, libdirs, libs, linkFlags, depKeys = {}, {}, {}, {}, {}
        local seenInc, seenLibDir, seenLib, seenFlag, seenKey = {}, {}, {}, {}, {}
        local function add_uniq(list, seen, v)
            if type(v) == "string" and v ~= "" and not seen[v] then
                seen[v] = true
                list[#list + 1] = v
            end
        end
        for _, dm in ipairs(M.collect_link_closure(ctx, seedDeps)) do
            if dm.key then add_uniq(depKeys, seenKey, dm.key) end
            for _, d in ipairs(dm.includes or {}) do add_uniq(includes, seenInc, d) end
            if dm.prefix and cfs.isdir(util.join(dm.prefix, "include")) then
                add_uniq(includes, seenInc, util.join(dm.prefix, "include"))
            end
            for _, d in ipairs(dm.libdirs or {}) do add_uniq(libdirs, seenLibDir, d) end
            if dm.prefix and cfs.isdir(util.join(dm.prefix, "lib")) then
                add_uniq(libdirs, seenLibDir, util.join(dm.prefix, "lib"))
            end
            for _, l in ipairs(dm.libs or {}) do add_uniq(libs, seenLib, l) end
            for _, lf in ipairs(dm.link_flags or dm.ldflags or {}) do add_uniq(linkFlags, seenFlag, lf) end
        end
        return {
            includes = includes,
            libdirs = libdirs,
            libs = libs,
            link_flags = linkFlags,
            dep_keys = depKeys,
        }
    end

    -- Resolve archiver (`ar`/`llvm-ar`) & `ranlib` strictly from active toolchain (ZERO bare host fallback!).
    local function resolve_ar_tools(tcEnv)
        local ar = (tc and type(tc.bintool) == "function") and tc.bintool("ar") or (tcEnv and tcEnv.AR)
        local ranlib = (tc and type(tc.bintool) == "function") and tc.bintool("ranlib") or (tcEnv and tcEnv.RANLIB)
        assert(ar and ar ~= "", "E_HOST_TOOL_FORBIDDEN: archiver (ar/llvm-ar) missing from active c-toolchain")
        return ar, ranlib
    end

    local function is_cxx_file(path)
        local low = tostring(path or ""):lower()
        return low:match("%.cpp$") or low:match("%.cc$") or low:match("%.cxx$") or low:match("%.mm$")
    end

    local function has_opt_flag(cflags)
        for _, f in ipairs(cflags or {}) do
            if tostring(f):match("^%-O") then return true end
        end
        return false
    end

    local function direct_compile_sources(ctx, opts, prof, buildEnv, pic)
        local sources = opts.sources or {}
        local objDir = util.join(ctx.build_dir, (opts.work_subdir or "obj") .. "_objs")
        fs.mkdirs(objDir)
        local cflags = opts.cflags or opts.compile_options or {}
        local incDirs = util.uniq(opts.include_dirs or {})
        local defines = opts.defines or {}
        local tcFlags = (type(tc.compile_flags) == "function") and tc.compile_flags(prof, opts) or {}
        local cxxAbiFlags = (type(tc.cxx_abi_flags) == "function") and tc.cxx_abi_flags(prof, opts) or {}
        local addDefaultOpt = not has_opt_flag(cflags)

        local hasCxx = false
        local tasks, objects, seenStem = {}, {}, {}
        local ccBin, cxxBin = nil, nil
        for idx, src in ipairs(sources) do
            local absSrc = util.isabs(src) and src or util.join(ctx.src_dir or ctx.build_dir, src)
            local isCxx = (is_cxx_file(absSrc) ~= nil)
            if isCxx then
                hasCxx = true
                cxxBin = cxxBin or tc.compiler("cxx")
            else
                ccBin = ccBin or tc.compiler("cc")
            end
            local stem = util.stem(absSrc)
            local objName = not seenStem[stem] and (stem .. ".o") or string.format("%s_%d.o", stem, idx)
            seenStem[stem] = true
            local obj = util.join(objDir, objName)
            local cmd = { isCxx and cxxBin or ccBin }
            if addDefaultOpt then
                cmd[#cmd + 1] = "-O2"
                cmd[#cmd + 1] = "-DNDEBUG"
            end
            for _, f in ipairs(tcFlags) do cmd[#cmd + 1] = f end
            if isCxx then
                for _, f in ipairs(cxxAbiFlags) do
                    local dup = false
                    for _, cf in ipairs(cflags) do if tostring(cf) == f then dup = true; break end end
                    if not dup then cmd[#cmd + 1] = f end
                end
            end
            if pic then cmd[#cmd + 1] = "-fPIC" end
            for _, d in ipairs(incDirs) do cmd[#cmd + 1] = "-I" .. tostring(d) end
            for _, def in ipairs(defines) do cmd[#cmd + 1] = "-D" .. tostring(def) end
            for _, f in ipairs(cflags) do cmd[#cmd + 1] = tostring(f) end
            cmd[#cmd + 1] = "-c"
            cmd[#cmd + 1] = absSrc
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = obj
            tasks[#tasks + 1] = { cmd = cmd, cwd = ctx.build_dir, env = buildEnv, log = ctx.log }
            objects[#objects + 1] = obj
        end

        if #tasks > 1 and type(ctx.parallel_exec) == "function" and (tonumber(ctx.jobs) or 0) ~= 1 then
            ctx.parallel_exec(tasks, { cwd = ctx.build_dir, env = buildEnv, log = ctx.log, jobs = ctx.jobs })
        else
            for _, t in ipairs(tasks) do
                ctx.exec(t.cmd, { cwd = t.cwd, env = t.env, log = t.log })
            end
        end
        return objects, hasCxx
    end

    local function append_link_args(cmd, prof, opts, hasCxx, rpaths)
        if hasCxx and type(tc.abi_link_flags) == "function" then
            for _, f in ipairs(tc.abi_link_flags(prof, opts) or {}) do cmd[#cmd + 1] = f end
        end
        local linkLibsOpt = opts.link_libs or opts.link_libraries or {}
        local hasFuseLd = false
        for _, f in ipairs(linkLibsOpt) do
            if tostring(f):find("-fuse-ld=", 1, true) then hasFuseLd = true; break end
        end
        if not hasFuseLd and type(tc.linker_flags) == "function" then
            for _, f in ipairs(tc.linker_flags() or {}) do cmd[#cmd + 1] = f end
        end
        for _, d in ipairs(util.uniq(opts.link_dirs or {})) do
            cmd[#cmd + 1] = "-L" .. tostring(d)
        end
        for _, rp in ipairs(rpaths or {}) do
            if prof.rpath_flags then
                for _, rf in ipairs(prof.rpath_flags(rp)) do cmd[#cmd + 1] = rf end
            elseif prof.os ~= "windows" then
                cmd[#cmd + 1] = "-Wl,-rpath," .. tostring(rp)
            end
        end
        local wholeLibs = opts.whole_archive_libs or {}
        if #wholeLibs > 0 then
            if prof.os == "macos" or prof.os == "darwin" then
                for _, wl in ipairs(wholeLibs) do
                    cmd[#cmd + 1] = "-Wl,-force_load," .. tostring(wl):gsub("\\", "/")
                end
            elseif prof.os == "windows" then
                for _, wl in ipairs(wholeLibs) do
                    cmd[#cmd + 1] = "-Wl,/WHOLEARCHIVE:" .. tostring(wl):gsub("\\", "/")
                end
            else
                cmd[#cmd + 1] = "-Wl,--whole-archive"
                for _, wl in ipairs(wholeLibs) do
                    cmd[#cmd + 1] = tostring(wl):gsub("\\", "/")
                end
                cmd[#cmd + 1] = "-Wl,--no-whole-archive"
            end
        end
        local isElf = (prof.os ~= "macos" and prof.os ~= "darwin" and prof.os ~= "windows")
        local staticArchiveCount = 0
        local hasExplicitGroup = false
        for _, l in ipairs(linkLibsOpt) do
            local s = tostring(l)
            if s:find("start-group", 1, true) then hasExplicitGroup = true end
            if s:match("%.a$") then staticArchiveCount = staticArchiveCount + 1 end
        end
        if isElf and staticArchiveCount >= 2 and not hasExplicitGroup then
            cmd[#cmd + 1] = "-Wl,--start-group"
        end
        for _, l in ipairs(linkLibsOpt) do
            local s = tostring(l)
            if s:sub(1, 1) == "-" or s:sub(1, 1) == "/" or s:match("^%a:[/\\]")
               or s:match("%.a$") or s:match("%.so") or s:match("%.dylib$") or s:match("%.lib$") then
                cmd[#cmd + 1] = s
            else
                cmd[#cmd + 1] = "-l" .. s
            end
        end
        if isElf and staticArchiveCount >= 2 and not hasExplicitGroup then
            cmd[#cmd + 1] = "-Wl,--end-group"
        end
    end

    -- Build a single self-declared lightweight atomic C/C++ library target (ZERO upstream giant build scripts!).
    -- Defaults to direct parallel `cc`/`cxx` + `ar`/`lld` compilation (<0.05s configure, <0.3s per atom!);
    -- set `opts.use_cmake = true` to explicitly invoke CMake/Ninja.
    function M.build_atomic_lib(ctx, opts)
        opts = opts or {}
        local libName = assert(opts.lib_name, "atomic.build_atomic_lib: missing lib_name")
        local sources = assert(opts.sources, "atomic.build_atomic_lib: missing sources")
        assert(#sources > 0, "atomic.build_atomic_lib(" .. libName .. "): empty source list")
        if tonumber(opts.max_sources) and #sources > tonumber(opts.max_sources) then
            error(string.format(
                "E_ATOMIC_BLOATED_UNIT: atomic port '%s' (%s) attempts to compile %d source files (> explicit max_sources=%d)",
                tostring((ctx and (ctx.port_id or ctx.name)) or libName), libName, #sources, tonumber(opts.max_sources)))
        end
        local prof = opts.profile or tc.target_profile(ctx.target_facts)
        local isShared = (opts.shared == true)
        local ver = tostring(opts.version or ctx.version or "1.0.0")
        local sover = tostring(opts.soversion or (ver:match("^(%d+)") or "0"))
        local rpaths = opts.rpaths or M.rpath_for_deps(prof, opts.dep_keys or {})
        local prefix = opts.prefix or ctx.prefix
        local tcEnv = (type(tc.build_env) == "function") and tc.build_env(ctx, { lightweight = (opts.use_cmake ~= true) }) or {}
        local buildEnv = M.merge_tc_env(ctx.env, tcEnv)

        if opts.use_cmake ~= true then
            local objects, hasCxx = direct_compile_sources(ctx, opts, prof, buildEnv, true)
            if tostring(opts.languages or ""):find("CXX", 1, true) then hasCxx = true end
            local libDir = util.join(prefix, "lib")
            fs.mkdirs(libDir)
            local names = M.shared_lib_names(libName, ver, sover, prof.os)
            if not isShared then
                local arBin, ranlibBin = resolve_ar_tools(tcEnv)
                local outArc = util.join(libDir, names.static)
                if fs.isfile(outArc) then fs.rm(outArc) end
                local batchSize = 80
                local batches = 0
                for i = 1, #objects, batchSize do
                    batches = batches + 1
                    local cmd = { arBin, (i == 1) and "rcs" or "rs", outArc }
                    for j = i, math.min(#objects, i + batchSize - 1) do
                        cmd[#cmd + 1] = objects[j]
                    end
                    ctx.exec(cmd, { cwd = ctx.build_dir, env = buildEnv, log = ctx.log })
                end
                if batches > 1 and ranlibBin and ranlibBin ~= "" then
                    ctx.exec({ ranlibBin, outArc }, { cwd = ctx.build_dir, env = buildEnv, log = ctx.log })
                end
                return { lib_name = libName, shared = false, path = outArc }
            else
                local linker = tc.compiler(hasCxx and "cxx" or "cc")
                local outReal = util.join(libDir, names.real)
                local cmd = { linker }
                for _, f in ipairs((type(tc.compile_flags) == "function") and tc.compile_flags(prof, opts) or {}) do
                    cmd[#cmd + 1] = f
                end
                cmd[#cmd + 1] = "-shared"
                if prof.os == "macos" or prof.os == "darwin" then
                    cmd[#cmd + 1] = "-Wl,-install_name,@rpath/" .. names.soname
                elseif prof.os ~= "windows" then
                    cmd[#cmd + 1] = "-Wl,-soname," .. names.soname
                end
                for _, obj in ipairs(objects) do cmd[#cmd + 1] = obj end
                cmd[#cmd + 1] = "-o"
                cmd[#cmd + 1] = outReal
                append_link_args(cmd, prof, opts, hasCxx, rpaths)
                ctx.exec(cmd, { cwd = ctx.build_dir, env = buildEnv, log = ctx.log })
                if prof.os ~= "windows" then
                    if names.soname ~= names.real then
                        fs.symlink(names.real, util.join(libDir, names.soname))
                    end
                    if names.link ~= names.soname then
                        fs.symlink(names.soname, util.join(libDir, names.link))
                    end
                end
                return { lib_name = libName, shared = true, path = outReal }
            end
        end

        local cmake = ctx.use("plugins/systems/cmake")
        local lang = opts.languages or "C"

        local function esc(p) return tostring(p):gsub("\\", "/") end
        local lines = {
            "cmake_minimum_required(VERSION 3.16)",
            string.format("project(%s VERSION %s LANGUAGES %s)", libName:gsub("[^%w_]", "_"), ver:match("^(%d+%.%d+%.?%d*)") or "1.0.0", lang),
            "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
            "set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)",
            "set(CMAKE_BUILD_WITH_INSTALL_RPATH OFF)",
            string.format("add_library(%s %s", libName:gsub("[^%w_]", "_"), isShared and "SHARED" or "STATIC"),
        }
        local tgt = libName:gsub("[^%w_]", "_")
        for _, s in ipairs(sources) do
            lines[#lines + 1] = '  "' .. esc(s) .. '"'
        end
        lines[#lines + 1] = ")"
        local propParts = { "OUTPUT_NAME " .. libName }
        if isShared then
            propParts[#propParts + 1] = 'VERSION "' .. ver .. '"'
            propParts[#propParts + 1] = 'SOVERSION "' .. sover .. '"'
            if #rpaths > 0 then
                propParts[#propParts + 1] = 'INSTALL_RPATH "' .. table.concat(rpaths, ";") .. '"'
            end
        end
        lines[#lines + 1] = "set_target_properties(" .. tgt .. " PROPERTIES " .. table.concat(propParts, " ") .. ")"
        if #(opts.include_dirs or {}) > 0 then
            local qi = {}
            for _, d in ipairs(util.uniq(opts.include_dirs)) do qi[#qi + 1] = '"' .. esc(d) .. '"' end
            lines[#lines + 1] = "target_include_directories(" .. tgt .. " PRIVATE " .. table.concat(qi, " ") .. ")"
        end
        if #(opts.defines or {}) > 0 then
            local qd = {}
            for _, d in ipairs(opts.defines) do
                if tostring(d):find('[%s"]', 1) then
                    qd[#qd + 1] = '"' .. tostring(d):gsub('\\', '\\\\'):gsub('"', '\\"') .. '"'
                else
                    qd[#qd + 1] = tostring(d)
                end
            end
            lines[#lines + 1] = "target_compile_definitions(" .. tgt .. " PRIVATE " .. table.concat(qd, " ") .. ")"
        end
        local cflags = opts.cflags or opts.compile_options or {}
        if #cflags > 0 then
            local qf = {}
            for _, f in ipairs(cflags) do qf[#qf + 1] = '"' .. tostring(f) .. '"' end
            lines[#lines + 1] = "target_compile_options(" .. tgt .. " PRIVATE " .. table.concat(qf, " ") .. ")"
        end
        if #(opts.link_dirs or {}) > 0 then
            local ql = {}
            for _, d in ipairs(util.uniq(opts.link_dirs)) do ql[#ql + 1] = '"' .. esc(d) .. '"' end
            lines[#lines + 1] = "target_link_directories(" .. tgt .. " PRIVATE " .. table.concat(ql, " ") .. ")"
        end
        local linkLibsOpt = opts.link_libs or opts.link_libraries or {}
        if #linkLibsOpt > 0 then
            local ql = {}
            for _, l in ipairs(linkLibsOpt) do
                if tostring(l):find("[/\\ ]") and not tostring(l):match('^".*"$') then
                    ql[#ql + 1] = '"' .. esc(l) .. '"'
                else
                    ql[#ql + 1] = tostring(l)
                end
            end
            lines[#lines + 1] = "target_link_libraries(" .. tgt .. " PRIVATE " .. table.concat(ql, " ") .. ")"
        end
        lines[#lines + 1] = "install(TARGETS " .. tgt .. " ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)"

        local cmDir = util.join(ctx.build_dir, opts.work_subdir or "cm_src")
        local cmBuild = util.join(ctx.build_dir, (opts.work_subdir or "cm_src") .. "_build")
        fs.mkdirs(cmDir)
        fs.write(util.join(cmDir, "CMakeLists.txt"), table.concat(lines, "\n") .. "\n")

        local tcEnv = (type(tc.build_env) == "function") and tc.build_env(ctx) or {}
        cmake.all({
            src = cmDir,
            build_dir = cmBuild,
            prefix = opts.prefix or ctx.prefix,
            final_prefix = ctx.final_prefix or ctx.logical_prefix,
            exec = ctx.exec,
            ctx_dep = ctx.dep,
            host_facts = ctx.host_facts,
            profile = prof,
            log = ctx.log,
            jobs = ctx.jobs,
            env = M.merge_tc_env(ctx.env, tcEnv),
            defines = util.merge({ CMAKE_BUILD_TYPE = "Release", BUILD_SHARED_LIBS = isShared and "ON" or "OFF" }, opts.cmake_defines or {}),
        })
        return { lib_name = libName, shared = isShared }
    end

    -- Section 7.0.3 Thin Assembly Engine: combine pre-built atomic static `.a` archives + optional
    -- tiny dispatch glue sources into a standard `lib<name>.a` or `lib<name>.so/.dylib/.dll`
    -- with ZERO recompilation of any atomic source file (100% cross-platform: Linux/macOS/BSD/Windows!).
    function M.assemble_library(ctx, opts)
        opts = opts or {}
        local prof = opts.profile or tc.target_profile(ctx.target_facts)
        local libName = assert(opts.lib_name, "atomic.assemble_library: missing lib_name")
        local atomArchives = opts.atom_archives or {}
        local glueSources = opts.glue_sources or {}
        assert(#atomArchives > 0 or #glueSources > 0, "atomic.assemble_library(" .. libName .. "): no atom archives or glue sources")
        local isShared = (opts.shared == true)
        local ver = tostring(opts.version or ctx.version or "1.0.0")
        local sover = tostring(opts.soversion or (ver:match("^(%d+)") or "0"))
        local prefix = opts.prefix or ctx.prefix
        local tcEnv = (type(tc.build_env) == "function") and tc.build_env(ctx, { lightweight = (opts.use_cmake ~= true) }) or {}
        local buildEnv = M.merge_tc_env(ctx.env, tcEnv)

        if not isShared then
            -- Static thin assembly: compile tiny glue sources (if any), unpack each atomic `.a` into
            -- its own isolated subdirectory (prevents same-basename `.o` collisions on all OSes,
            -- works on Apple `ar` where `ar -M` does not exist!), then archive into `lib<name>.a`.
            local arBin, ranlibBin = resolve_ar_tools(tcEnv)
            local allArchives = {}
            if #glueSources > 0 then
                local glueStage = util.join(ctx.build_dir, "glue_stage")
                fs.mkdirs(glueStage)
                M.build_atomic_lib(ctx, util.merge(opts, {
                    lib_name = libName .. "_glue",
                    sources = glueSources,
                    shared = false,
                    prefix = glueStage,
                    work_subdir = "cm_glue",
                }))
                local glueArc = M.find_dep_lib({ prefix = glueStage }, { libName .. "_glue" }, { static_only = true })
                assert(glueArc, "atomic.assemble_library: failed to locate compiled glue archive")
                allArchives[#allArchives + 1] = glueArc
            end
            local cfs = (type(ctx) == "table" and ctx.fs) or fs
            for _, a in ipairs(atomArchives) do
                assert(cfs.isfile(a) or cfs.is_symlink(a), "atomic.assemble_library: missing atom archive " .. tostring(a))
                allArchives[#allArchives + 1] = a
            end

            local mergeRoot = util.join(ctx.build_dir, "merge_objs")
            fs.mkdirs(mergeRoot)
            local flatObjs = {}
            for idx, arc in ipairs(allArchives) do
                local sub = util.join(mergeRoot, string.format("a%03d", idx))
                fs.mkdirs(sub)
                ctx.exec({ arBin, "x", arc }, { cwd = sub, env = buildEnv, log = ctx.log })
                local members = fs.listdir(sub) or {}
                table.sort(members)
                for _, fn in ipairs(members) do
                    if fn:match("%.o$") or fn:match("%.obj$") then
                        local srcObj = util.join(sub, fn)
                        local dstObj = util.join(mergeRoot, string.format("a%03d_%s", idx, fn))
                        fs.rename(srcObj, dstObj)
                        flatObjs[#flatObjs + 1] = dstObj
                    end
                end
            end
            assert(#flatObjs > 0, "atomic.assemble_library(" .. libName .. "): no object files extracted")

            local libDir = util.join(prefix, "lib")
            fs.mkdirs(libDir)
            local names = M.shared_lib_names(libName, ver, sover, prof.os)
            local outArc = util.join(libDir, names.static)
            if fs.isfile(outArc) then fs.rm(outArc) end
            -- Batch archive creation to stay well below Windows command-line length limits.
            local batchSize = 80
            local batches = 0
            for i = 1, #flatObjs, batchSize do
                batches = batches + 1
                local cmd = { arBin, (i == 1) and "rcs" or "rs", outArc }
                for j = i, math.min(#flatObjs, i + batchSize - 1) do
                    cmd[#cmd + 1] = flatObjs[j]
                end
                ctx.exec(cmd, { cwd = mergeRoot, env = buildEnv, log = ctx.log })
            end
            if batches > 1 and ranlibBin and ranlibBin ~= "" then
                ctx.exec({ ranlibBin, outArc }, { cwd = mergeRoot, env = buildEnv, log = ctx.log })
            end
            return { lib_name = libName, shared = false, path = outArc }
        end

        -- Shared thin assembly: link pre-built atomic `.a` archives with platform-exact whole-archive flags.
        local sources = {}
        for _, s in ipairs(glueSources) do sources[#sources + 1] = s end
        if #sources == 0 then
            local stubPath = util.join(ctx.build_dir, "gcpkg_assembly_anchor.c")
            fs.write(stubPath, "/* gcpkg thin shared assembly anchor */\nint _gcpkg_" .. libName:gsub("[^%w_]", "_") .. "_anchor(void) { return 0; }\n")
            sources[1] = stubPath
        end

        local linkLibs = {}
        local isMac = (prof.os == "macos" or prof.os == "darwin")
        local isWin = (prof.os == "windows")
        if isMac then
            for _, a in ipairs(atomArchives) do
                linkLibs[#linkLibs + 1] = "-Wl,-force_load," .. tostring(a):gsub("\\", "/")
            end
        elseif isWin then
            for _, a in ipairs(atomArchives) do
                linkLibs[#linkLibs + 1] = "-Wl,/WHOLEARCHIVE:" .. tostring(a):gsub("\\", "/")
            end
        else
            linkLibs[#linkLibs + 1] = "-Wl,--start-group"
            linkLibs[#linkLibs + 1] = "-Wl,--whole-archive"
            for _, a in ipairs(atomArchives) do
                linkLibs[#linkLibs + 1] = tostring(a):gsub("\\", "/")
            end
            linkLibs[#linkLibs + 1] = "-Wl,--no-whole-archive"
            linkLibs[#linkLibs + 1] = "-Wl,--end-group"
        end
        for _, ext in ipairs(opts.link_libs or opts.link_libraries or {}) do
            linkLibs[#linkLibs + 1] = ext
        end
        return M.build_atomic_lib(ctx, util.merge(opts, {
            sources = sources,
            shared = true,
            link_libs = linkLibs,
            work_subdir = "cm_shared_asm",
        }))
    end

    -- Build a single self-declared lightweight atomic C/C++ executable target (ZERO upstream giant build scripts!).
    -- Defaults to direct parallel `cc`/`cxx` + `lld` compilation; set `opts.use_cmake = true` for CMake/Ninja.
    function M.build_atomic_exe(ctx, opts)
        opts = opts or {}
        local exeName = assert(opts.exe_name, "atomic.build_atomic_exe: missing exe_name")
        local sources = assert(opts.sources, "atomic.build_atomic_exe: missing sources")
        assert(#sources > 0, "atomic.build_atomic_exe(" .. exeName .. "): empty source list")
        if tonumber(opts.max_sources) and #sources > tonumber(opts.max_sources) then
            error(string.format(
                "E_ATOMIC_BLOATED_UNIT: atomic exe '%s' (%s) attempts to compile %d source files (> explicit max_sources=%d)",
                tostring((ctx and (ctx.port_id or ctx.name)) or exeName), exeName, #sources, tonumber(opts.max_sources)))
        end
        local prof = opts.profile or tc.target_profile(ctx.target_facts)
        local rpaths = opts.rpaths or M.rpath_for_deps(prof, opts.dep_keys or {})
        local prefix = opts.prefix or ctx.prefix
        local tcEnv = (type(tc.build_env) == "function") and tc.build_env(ctx, { lightweight = (opts.use_cmake ~= true) }) or {}
        local buildEnv = M.merge_tc_env(ctx.env, tcEnv)

        if opts.use_cmake ~= true then
            local objects, hasCxx = direct_compile_sources(ctx, opts, prof, buildEnv, false)
            if tostring(opts.languages or ""):find("CXX", 1, true) then hasCxx = true end
            local binDir = util.join(prefix, "bin")
            fs.mkdirs(binDir)
            local ext = (prof.os == "windows" and not exeName:lower():match("%.exe$")) and ".exe" or ""
            local outExe = util.join(binDir, exeName .. ext)
            local linker = tc.compiler(hasCxx and "cxx" or "cc")
            local cmd = { linker }
            for _, f in ipairs((type(tc.compile_flags) == "function") and tc.compile_flags(prof, opts) or {}) do
                cmd[#cmd + 1] = f
            end
            for _, obj in ipairs(objects) do cmd[#cmd + 1] = obj end
            cmd[#cmd + 1] = "-o"
            cmd[#cmd + 1] = outExe
            append_link_args(cmd, prof, opts, hasCxx, rpaths)
            ctx.exec(cmd, { cwd = ctx.build_dir, env = buildEnv, log = ctx.log })
            return { binaries = { binDir }, exports_link_artifacts = false }
        end

        local cmake = ctx.use("plugins/systems/cmake")
        local lang = opts.languages or "C"

        local function esc(p) return tostring(p):gsub("\\", "/") end
        local tgt = exeName:gsub("[^%w_]", "_") .. "_bin"
        local lines = {
            "cmake_minimum_required(VERSION 3.16)",
            string.format("project(%s LANGUAGES %s)", tgt, lang),
            "set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)",
            "set(CMAKE_BUILD_WITH_INSTALL_RPATH OFF)",
            "add_executable(" .. tgt,
        }
        for _, s in ipairs(sources) do lines[#lines + 1] = '  "' .. esc(s) .. '"' end
        lines[#lines + 1] = ")"
        local propParts = { "OUTPUT_NAME " .. exeName }
        if #rpaths > 0 then
            propParts[#propParts + 1] = 'INSTALL_RPATH "' .. table.concat(rpaths, ";") .. '"'
        end
        lines[#lines + 1] = "set_target_properties(" .. tgt .. " PROPERTIES " .. table.concat(propParts, " ") .. ")"
        if #(opts.include_dirs or {}) > 0 then
            local qi = {}
            for _, d in ipairs(util.uniq(opts.include_dirs)) do qi[#qi + 1] = '"' .. esc(d) .. '"' end
            lines[#lines + 1] = "target_include_directories(" .. tgt .. " PRIVATE " .. table.concat(qi, " ") .. ")"
        end
        if #(opts.defines or {}) > 0 then
            local qd = {}
            for _, d in ipairs(opts.defines) do
                if tostring(d):find('[%s"]', 1) then
                    qd[#qd + 1] = '"' .. tostring(d):gsub('\\', '\\\\'):gsub('"', '\\"') .. '"'
                else
                    qd[#qd + 1] = tostring(d)
                end
            end
            lines[#lines + 1] = "target_compile_definitions(" .. tgt .. " PRIVATE " .. table.concat(qd, " ") .. ")"
        end
        local cflags = opts.cflags or opts.compile_options or {}
        if #cflags > 0 then
            local qf = {}
            for _, f in ipairs(cflags) do qf[#qf + 1] = '"' .. tostring(f) .. '"' end
            lines[#lines + 1] = "target_compile_options(" .. tgt .. " PRIVATE " .. table.concat(qf, " ") .. ")"
        end
        if #(opts.link_dirs or {}) > 0 then
            local ql = {}
            for _, d in ipairs(util.uniq(opts.link_dirs)) do ql[#ql + 1] = '"' .. esc(d) .. '"' end
            lines[#lines + 1] = "target_link_directories(" .. tgt .. " PRIVATE " .. table.concat(ql, " ") .. ")"
        end
        local linkLibsOpt = opts.link_libs or opts.link_libraries or {}
        if #linkLibsOpt > 0 then
            local ql = {}
            for _, l in ipairs(linkLibsOpt) do
                if tostring(l):find("[/\\ ]") and not tostring(l):match('^".*"$') then
                    ql[#ql + 1] = '"' .. esc(l) .. '"'
                else
                    ql[#ql + 1] = tostring(l)
                end
            end
            lines[#lines + 1] = "target_link_libraries(" .. tgt .. " PRIVATE " .. table.concat(ql, " ") .. ")"
        end
        lines[#lines + 1] = "install(TARGETS " .. tgt .. " RUNTIME DESTINATION bin)"

        local cmDir = util.join(ctx.build_dir, opts.work_subdir or "cm_exe_src")
        local cmBuild = util.join(ctx.build_dir, (opts.work_subdir or "cm_exe_src") .. "_build")
        fs.mkdirs(cmDir)
        fs.write(util.join(cmDir, "CMakeLists.txt"), table.concat(lines, "\n") .. "\n")

        local tcEnv = (type(tc.build_env) == "function") and tc.build_env(ctx) or {}
        cmake.all({
            src = cmDir,
            build_dir = cmBuild,
            prefix = opts.prefix or ctx.prefix,
            final_prefix = ctx.final_prefix or ctx.logical_prefix,
            exec = ctx.exec,
            ctx_dep = ctx.dep,
            host_facts = ctx.host_facts,
            profile = prof,
            log = ctx.log,
            jobs = ctx.jobs,
            env = M.merge_tc_env(ctx.env, tcEnv),
            defines = util.merge({ CMAKE_BUILD_TYPE = "Release" }, opts.cmake_defines or {}),
        })
        return { binaries = { util.join(opts.prefix or ctx.prefix, "bin") }, exports_link_artifacts = false }
    end

    -- §7.0.4 Source-Level Decomposition Patching helper (deterministic, work-dir-only, hard E_PATCH_APPLY_FAILED on drift).
    -- Reads `srcPath`, applies each literal (or Lua-pattern when `rule.pattern == true`) replacement in `rules`,
    -- validates exact match count against `[min_matches .. max_matches]` (default `[1 .. 1]`), and writes `dstPath`.
    -- NEVER modifies immutable shared cache: callers must pass a `dstPath` inside `ctx.build_dir` (or isolated work copy).
    function M.patch_file_anchors(srcPath, dstPath, rules, opts)
        opts = opts or {}
        local cfs = opts.fs or fs
        if not cfs.isfile(srcPath) then
            error(string.format("E_PATCH_APPLY_FAILED: %s: source file not found: %s",
                tostring(opts.port or "atomic"), tostring(srcPath)))
        end
        local txt = cfs.read(srcPath)
        if type(txt) ~= "string" then
            error(string.format("E_PATCH_APPLY_FAILED: %s: failed to read: %s",
                tostring(opts.port or "atomic"), tostring(srcPath)))
        end
        local function lit_escape(s)
            return tostring(s):gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        end
        local function rep_escape(s)
            return tostring(s):gsub("%%", "%%%%")
        end
        for i, rule in ipairs(rules or {}) do
            local desc = tostring(rule.desc or ("rule#" .. tostring(i)))
            local minM = rule.min_matches
            if minM == nil then minM = 1 end
            local maxM = rule.max_matches
            if maxM == nil then maxM = 1 end
            local pat = rule.pattern and tostring(rule.find) or lit_escape(rule.find)
            local rep = rule.pattern and rule.replace or rep_escape(rule.replace)
            local newTxt, count = txt:gsub(pat, rep)
            if count < minM or (maxM >= 0 and count > maxM) then
                error(string.format(
                    "E_PATCH_APPLY_FAILED: %s: anchor mismatch in %s for '%s' (matched %d, expected [%d..%s])",
                    tostring(opts.port or "atomic"), tostring(srcPath), desc, count, minM,
                    maxM < 0 and "inf" or tostring(maxM)
                ))
            end
            txt = newTxt
        end
        local parent = dstPath:match("^(.*)[/\\][^/\\]+$")
        if parent and parent ~= "" then fs.mkdirs(parent) end
        fs.write(dstPath, txt)
        return dstPath
    end

    -- §7.0.4 Apply versioned unified `.patch` files via declared `@patch` provider inside an isolated work dir.
    function M.apply_unified_patches(ctx, workDir, patchFiles, opts)
        opts = opts or {}
        if not patchFiles or #patchFiles == 0 then return end
        local patcher = ctx.use("@patch")
        if not patcher or type(patcher.apply) ~= "function" then
            error("E_PATCH_APPLY_FAILED: @patch provider not available in VisibilityClosure")
        end
        for _, pf in ipairs(patchFiles) do
            local ok, err = pcall(patcher.apply, workDir, pf, {
                strip = opts.strip or 1,
                fs = ctx.fs,
                port = ctx.name,
            })
            if not ok then
                error(string.format("E_PATCH_APPLY_FAILED: %s: failed applying patch %s: %s",
                    tostring(ctx.name or "atomic"), tostring(pf), tostring(err)))
            end
        end
    end

    -- Shared atomic family helper: look up an OS-keyed value with `.default` fallback.
    function M.lookup_by_os(tbl, osName)
        if type(tbl) ~= "table" then return "" end
        if tbl[osName] ~= nil then return tbl[osName] end
        return tbl.default or ""
    end

    -- Shared atomic family helper: synthesize formal ABI table from `platform_macros.yaml` `abi_defaults`.
    function M.formal_abi_for(ctx, macros)
        local defs = (macros and macros.abi_defaults) or {}
        local tgt = (ctx and ctx.target_facts) or {}
        local osName = tgt.os or defs.default_os
        local libc = tgt.libc or M.lookup_by_os(defs.libc_by_os, osName)
        local abi = { os = osName, arch = tgt.arch or defs.default_arch, libc = libc }
        if libc == M.lookup_by_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
            abi.min_glibc = defs.min_glibc
        end
        return abi
    end

    -- Shared atomic family helper: emit relocatable `*Config.cmake`, `.pc`, and standard manifest export record.
    function M.export_lib_metadata(ctx, prof, macros, opts)
        local isShared = opts.shared == true
        local verInfo = M.parse_semver(opts.version or ctx.version or (macros and macros.version))
        local sover = tostring(opts.soversion or (macros and macros.abi_defaults and macros.abi_defaults.soversion))
        local names = M.shared_lib_names(opts.lib_name, verInfo.version, sover, prof.os)
        ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
        local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
            or ("lib/" .. names.static)
        M.write_cmake_config({
            prefix = ctx.prefix,
            package = opts.cmake_package,
            target = opts.cmake_target,
            version = verInfo.version,
            kind = isShared and "SHARED" or "STATIC",
            location = loc,
            soname = isShared and names.soname or nil,
            find_deps = opts.find_deps,
            link_libraries = opts.link_libraries,
            artifact_key = ctx.key,
        })
        M.write_pc({
            prefix = ctx.prefix,
            name = opts.pc_name,
            description = opts.pc_description or opts.pc_name,
            version = verInfo.version,
            requires = opts.pc_requires,
            libs = { "-l" .. opts.lib_name },
        })
        local incs = {}
        if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
        return {
            scope = "store",
            portable = true,
            includes = incs,
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { opts.lib_name },
            linkage = isShared and "shared" or "static",
            cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
            pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        }
    end

    return M
end
