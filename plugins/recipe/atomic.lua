-- Lightweight Atomic Build Toolbox (`plugins/recipe/atomic.lua`)
-- (Boundaries #48, #49, #67: zero monolith configure, layered platform_macros.yaml inheritance,
-- pure relative Config.cmake with IMPORTED_SONAME & global guard, relocatable `.pc` via `${pcfiledir}/../..`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local versionMod = require("gcpkg.version")
local featuresMod = require("gcpkg.features")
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
    -- `autoheader` treats every `#undef` as config.status does: one without a value becomes a comment, so that it does not
    -- cancel what the compiler predefines. With `strict`, a `@VAR@` without a value is an error instead of an empty string.
    -- `defaults` maps the beginning of a name to the value of all `@VAR@` that begin so and have none of their own.
    -- `inserts` puts a text after every line that contains the key (sed's `/key/r file`).
    function M.render_config_h(opts)
        opts = opts or {}
        local macros = opts.macros or {}
        local outPath = assert(opts.output, "atomic.render_config_h: missing output")
        local function var(k)
            if macros[k] ~= nil then return macros[k] end
            for _, prefix in ipairs(util.keys(opts.defaults or {})) do
                if k:sub(1, #prefix) == prefix then return opts.defaults[prefix] end
            end
            if opts.strict then error("E_PORT_MISSING_DATA_YAML: no value for @" .. k .. "@ in " .. tostring(opts.template)) end
        end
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
                elseif unName and (opts.autoheader or macros[unName] ~= nil) then
                    local v = macros[unName]
                    if not v then
                        lines[#lines + 1] = "/* #undef " .. unName .. " */"
                    elseif v == true then
                        lines[#lines + 1] = "#define " .. unName .. " 1"
                    else
                        lines[#lines + 1] = "#define " .. unName .. " " .. tostring(v)
                    end
                else
                    local sub = line:gsub("@([%w_]+)@", function(k)
                        local v = var(k)
                        if v == nil or v == false then return "" end
                        if v == true then return "1" end
                        return tostring(v)
                    end)
                    lines[#lines + 1] = sub
                    for _, key in ipairs(util.keys(opts.inserts or {})) do
                        if line:find(key, 1, true) then lines[#lines + 1] = opts.inserts[key] end
                    end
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
        local ownPrefix = {
            "  get_filename_component(_IMPORT_PREFIX \"${CMAKE_CURRENT_LIST_FILE}\" PATH)",
            "  get_filename_component(_IMPORT_PREFIX \"${_IMPORT_PREFIX}\" PATH)",
            "  get_filename_component(_IMPORT_PREFIX \"${_IMPORT_PREFIX}\" PATH)",
            "  get_filename_component(_IMPORT_PREFIX \"${_IMPORT_PREFIX}\" PATH)",
        }
        local lines = util.concat({
            "get_property(_gcpkg_loaded GLOBAL PROPERTY " .. guard .. ")",
            "if(NOT _gcpkg_loaded)",
            "  set_property(GLOBAL PROPERTY " .. guard .. " TRUE)",
        }, ownPrefix)
        -- Pure relative transitive find_package calls (NEVER embed host absolute paths!)
        for _, dep in ipairs(opts.find_deps or {}) do
            lines[#lines + 1] = string.format(
                "  if(NOT TARGET %s)\n    find_package(%s CONFIG REQUIRED PATHS \"${_IMPORT_PREFIX}/../%s/lib/cmake/%s\" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)\n  endif()",
                tostring(dep.target), tostring(dep.package), tostring(dep.key), tostring(dep.package))
        end
        -- The config files just loaded share this scope and left their own prefix behind.
        if #(opts.find_deps or {}) > 0 then lines = util.concat(lines, ownPrefix) end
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
        local incPropDirs = {}
        for _, rel in ipairs(opts.include_dirs or { "include" }) do
            incPropDirs[#incPropDirs + 1] = "${_IMPORT_PREFIX}/" .. tostring(rel):gsub("^/+", "")
        end
        local props = { 'INTERFACE_INCLUDE_DIRECTORIES "' .. table.concat(incPropDirs, ";") .. '"' }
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
        if #(opts.link_options or {}) > 0 then
            props[#props + 1] = 'INTERFACE_LINK_OPTIONS "' .. table.concat(opts.link_options, ";") .. '"'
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
        -- `quote_dirs` stand for the directory of the source file: only `#include "..."` looks there first. Compilers
        -- without `-iquote` search them for both kinds of includes.
        local quoteDirs = util.uniq(opts.quote_dirs or {})
        local incDirs = util.uniq(util.concat(opts.include_dirs, quoteDirs))
        if prof.os == "windows" then
            incDirs, quoteDirs = util.uniq(util.concat(quoteDirs, incDirs)), {}
        end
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
            for _, d in ipairs(quoteDirs) do
                cmd[#cmd + 1] = "-iquote"
                cmd[#cmd + 1] = tostring(d)
            end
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

    -- Windows limits a command line to 32767 characters, and one program may be linked from hundreds of atoms. Every
    -- compiler driver takes the arguments from a response file instead.
    local function exec_link(ctx, cmd, env, outPath)
        local len = 0
        for _, a in ipairs(cmd) do len = len + #tostring(a) + 1 end
        if len > 30000 then
            local args = {}
            for i = 2, #cmd do args[#args + 1] = '"' .. tostring(cmd[i]):gsub('[\\"]', "\\%0") .. '"' end
            local rsp = util.join(ctx.build_dir, util.basename(outPath) .. ".rsp")
            fs.write(rsp, table.concat(args, "\n") .. "\n")
            cmd = { cmd[1], "@" .. rsp }
        end
        ctx.exec(cmd, { cwd = ctx.build_dir, env = env, log = ctx.log })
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
                exec_link(ctx, cmd, buildEnv, outReal)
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
        local searchDirs = util.uniq(util.concat(opts.quote_dirs, opts.include_dirs))
        if #searchDirs > 0 then
            local qi = {}
            for _, d in ipairs(searchDirs) do qi[#qi + 1] = '"' .. esc(d) .. '"' end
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
            fs.write(stubPath, "/* gcpkg thin shared assembly anchor: an object without symbols, the exports are those of the atoms */\ntypedef int _gcpkg_" .. libName:gsub("[^%w_]", "_") .. "_anchor;\n")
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
            exec_link(ctx, cmd, buildEnv, outExe)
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
        local searchDirs = util.uniq(util.concat(opts.quote_dirs, opts.include_dirs))
        if #searchDirs > 0 then
            local qi = {}
            for _, d in ipairs(searchDirs) do qi[#qi + 1] = '"' .. esc(d) .. '"' end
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

    -- Shared atomic family helper: locate family root containing `markerFile` (default `platform_macros.yaml`).
    function M.family_dir_for(ctx, markerFile)
        local marker = markerFile or "platform_macros.yaml"
        local pdir = (ctx and ctx.port_dir) or "."
        local cfs = (ctx and ctx.fs) or fs
        if cfs and cfs.isfile(util.join(pdir, marker)) then return pdir end
        if ctx and ctx.family_dir and cfs and cfs.isfile(util.join(ctx.family_dir, marker)) then
            return ctx.family_dir
        end
        return util.dirname(pdir)
    end

    -- Shared atomic family helper: read & parse a YAML file relative to the family root.
    function M.read_family_yaml(ctx, relPath, markerFile)
        local yaml = require("gcpkg.yaml")
        local full = util.join(M.family_dir_for(ctx, markerFile), relPath)
        local cfs = (ctx and ctx.fs) or fs
        local txt = cfs and cfs.read(full) or nil
        if not txt then
            error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full))
        end
        return yaml.parse(txt) or {}
    end

    -- Shared atomic family helper: derive leaf atom key from `ctx.port_id` / `ctx.name`.
    function M.atom_key_from_ctx(ctx)
        local raw = tostring((ctx and (ctx.port_id or ctx.name)) or "")
        local leaf = raw:match("([^/]+)$")
        if not leaf or leaf == "" then
            error("E_PORT_MISSING_DATA_YAML: cannot derive atom name from port id '" .. raw .. "'")
        end
        return leaf
    end

    -- Shared atomic family helper: synthesize formal ABI table from `platform_macros.yaml` `abi_defaults`.
    function M.formal_abi_for(ctx, macros, isCxx)
        local defs = (macros and macros.abi_defaults) or {}
        local tgt = (ctx and ctx.target_facts) or {}
        local osName = tgt.os or defs.default_os
        local libc = tgt.libc or M.lookup_by_os(defs.libc_by_os, osName)
        local abi = { os = osName, arch = tgt.arch or defs.default_arch, libc = libc }
        if libc == M.lookup_by_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
            abi.min_glibc = defs.min_glibc
        end
        if isCxx then
            local stdlib = tgt.stdlib or M.lookup_by_os(defs.stdlib_by_os, osName)
            if stdlib and stdlib ~= "" then abi.stdlib = stdlib end
        end
        return abi
    end

    -- `whole_archive: true` marks a library whose objects announce themselves from static constructors (7-Zip's formats
    -- and codecs). No symbol refers to them, so a linker would leave them out: a static library because nothing asks for
    -- its members, a shared one under `--as-needed`, which is the default on some systems. The flag is one argument,
    -- which keeps its parts together wherever link lines are sorted or stripped of duplicates.
    local function whole_archive_flag(osName, lib)
        lib = tostring(lib):gsub("\\", "/")
        local isArchive = lib:match("%.a$") or lib:match("%.lib$")
        if osName == "macos" or osName == "darwin" then return isArchive and "-Wl,-force_load," .. lib or lib end
        if osName == "windows" then return isArchive and "-Wl,/WHOLEARCHIVE:" .. lib or lib end
        if isArchive then return "-Wl,--whole-archive," .. lib .. ",--no-whole-archive" end
        return "-Wl,--push-state,--no-as-needed," .. lib .. ",--pop-state"
    end

    -- Shared atomic family helper: emit relocatable `*Config.cmake`, `.pc`, and standard manifest export record.
    function M.export_lib_metadata(ctx, prof, macros, opts)
        local isShared = opts.shared == true
        local verInfo = M.parse_semver(opts.version or ctx.version or (macros and macros.version))
        local sover = tostring(opts.soversion or (macros and macros.abi_defaults and macros.abi_defaults.soversion) or "0")
        local names = M.shared_lib_names(opts.lib_name, verInfo.version, sover, prof.os)
        ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
        local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
            or ("lib/" .. names.static)
        local whole = opts.whole_archive == true and not isShared
        local keepShared = opts.whole_archive == true and isShared
        local linkLibraries = opts.link_libraries
        if whole then
            linkLibraries = util.concat({ whole_archive_flag(prof.os, "${_IMPORT_PREFIX}/" .. loc) }, linkLibraries or {})
        end
        M.write_cmake_config({
            prefix = ctx.prefix,
            package = opts.cmake_package,
            target = opts.cmake_target,
            version = verInfo.version,
            kind = isShared and "SHARED" or (whole and "INTERFACE" or "STATIC"),
            location = (not whole) and loc or nil,
            soname = isShared and names.soname or nil,
            find_deps = opts.find_deps,
            link_libraries = linkLibraries,
            link_options = keepShared and prof.os ~= "macos" and prof.os ~= "windows" and { "-Wl,--no-as-needed" } or nil,
            artifact_key = ctx.key,
        })
        local sysFlags = {}
        for _, l in ipairs(opts.sys_libs or {}) do sysFlags[#sysFlags + 1] = "-l" .. l end
        M.write_pc({
            prefix = ctx.prefix,
            name = opts.pc_name,
            description = opts.pc_description or opts.pc_name,
            version = verInfo.version,
            requires = opts.pc_requires,
            libs = util.concat({ whole and whole_archive_flag(prof.os, "${libdir}/" .. names.static)
                or keepShared and whole_archive_flag(prof.os, "-l" .. opts.lib_name) or ("-l" .. opts.lib_name) }, sysFlags),
        })
        local incs = {}
        if type(opts.hdr_incs) == "table" then
            for _, d in ipairs(opts.hdr_incs) do incs[#incs + 1] = d end
        elseif opts.hdr_inc then
            incs[#incs + 1] = opts.hdr_inc
        end
        return {
            scope = "store",
            portable = true,
            includes = util.uniq(incs),
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { opts.lib_name },
            linkage = isShared and "shared" or "static",
            cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
            pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        }
    end

    -- Evaluate a `when:` predicate with the grammar of `features.yaml` (value lists, `not`, `any`, ...).
    -- `not_os: <os>` stays valid as shorthand for `os: { not: <os> }`.
    local function matches_when(whenTbl, ctx, macros)
        if type(whenTbl) ~= "table" then return true end
        local defs = (macros and macros.abi_defaults) or {}
        local tgt = (ctx and ctx.target_facts) or {}
        local prof = (tc and type(tc.target_profile) == "function") and tc.target_profile(tgt) or {}
        local facts = {
            os = tgt.os or prof.os or defs.default_os,
            arch = tgt.arch or prof.arch or defs.default_arch,
            libc = tgt.libc or prof.libc,
            kernel = prof.kernel, family = prof.family, bits = prof.bits, endian = prof.endian,
        }
        local pred = {}
        for k, want in pairs(whenTbl) do
            if k == "not_os" then
                if facts.os == want then return false end
            else
                pred[k] = want
            end
        end
        return featuresMod.eval_when(pred, facts)
    end

    -- Dependencies are declared by name. `"hist"` or `{ atom: "hist", feature: ..., when: ... }` is a sibling atom: its
    -- port id and library / CMake / pkg-config names come from `macros.atoms`. `{ ext: "xxh64", ... }` is an entry of
    -- `macros.external_deps`, whose `defines` apply to every atom bound to it. Full `{ id, lib, ... }` specs stay valid.
    local function resolve_dep_spec(macros, d)
        local ref = (type(d) == "string") and { atom = d } or d
        if not ref.atom and not ref.ext then return ref end
        local a = ref.atom and (macros.atoms or {})[ref.atom] or (macros.external_deps or {})[ref.ext or ""]
        if type(a) ~= "table" then
            error("E_PORT_MISSING_DATA_YAML: " .. tostring(macros.family) .. " references unknown dependency '" .. tostring(ref.atom or ref.ext) .. "'")
        end
        if ref.ext then return util.merge(a, ref) end
        return util.merge({
            id = tostring(macros.family) .. "/" .. ref.atom,
            lib = a.lib_name, cmake_package = a.cmake_package, cmake_target = a.cmake_target, pc_name = a.pc_name,
            whole_archive = a.whole_archive,
        }, ref)
    end

    -- Resolved dependency specs of `list` that apply to the active features and the target platform.
    local function active_dep_specs(ctx, macros, list)
        local af, out = ctx.active_features or {}, {}
        for _, d in ipairs(list or {}) do
            local spec = resolve_dep_spec(macros, d)
            if (not spec.feature or af[spec.feature] == true) and matches_when(spec.when, ctx, macros) then
                out[#out + 1] = spec
            end
        end
        return out
    end

    local function append_feature_defines(defines, ctx, spec)
        local af = ctx.active_features or {}
        for _, feat in ipairs(util.keys(spec.feature_defines or {})) do
            if af[feat] == true then
                for _, d in ipairs(spec.feature_defines[feat]) do defines[#defines + 1] = d end
            end
        end
    end

    -- §7.0.4: cut one upstream file down to what `dstPath` may contain, following the family patch YAML `patchRel`.
    local function patch_family_file(ctx, src, rel, dstPath, patchRel)
        local doc = M.read_family_yaml(ctx, patchRel)
        if doc.source_file ~= rel then
            error(string.format("E_PATCH_APPLY_FAILED: %s: %s patches '%s', not '%s'",
                tostring(ctx.name), tostring(patchRel), tostring(doc.source_file), tostring(rel)))
        end
        return M.patch_file_anchors(util.join(src, rel), dstPath, doc.rules or {}, { port = ctx.name, fs = ctx.fs })
    end

    -- Resolve translation units. An entry is a path, or `{ src: <path>, when: <predicate>, patch: <family yaml> }`:
    -- `when` gates arch/OS specific files, `patch` selects by function inside a file that several atoms share.
    -- `{ file: <path in the family directory> }` is a source the port itself brings along, such as the few lines that
    -- connect an upstream interface to the port of a library which upstream carries as a private copy.
    -- Also returns the family's private include directories, and those upstream's relative `#include "..."` lines rely
    -- on: the file's own directory, both in the source tree (the patched copy lives elsewhere) and in the private headers.
    local function resolve_sources(ctx, macros, entries, src, hdrDep)
        local internal = (macros.headers or {}).internal
        local sources, incDirs, quoteDirs = {}, {}, {}
        for _, entry in ipairs(entries or {}) do
            local e = (type(entry) == "table") and entry or { src = entry }
            if matches_when(e.when, ctx, macros) and e.file then
                local txt = ctx.fs.read(util.join(M.family_dir_for(ctx), e.file))
                assert(txt, "E_PORT_MISSING_DATA_YAML: " .. tostring(ctx.port_id or ctx.name) .. ": missing " .. tostring(e.file))
                local p = util.join(ctx.build_dir, "port_src", util.basename(e.file))
                ctx.fs.mkdirs(util.dirname(p))
                ctx.fs.write(p, txt)
                sources[#sources + 1] = p
            elseif matches_when(e.when, ctx, macros) then
                local p, dir = util.join(src, e.src), util.dirname(e.src)
                assert(ctx.fs.isfile(p), tostring(ctx.port_id or ctx.name) .. ": missing source " .. p)
                if e.patch then
                    p = patch_family_file(ctx, src, e.src, util.join(ctx.build_dir, "patched_src", e.src), e.patch)
                    quoteDirs[#quoteDirs + 1] = util.join(src, dir)
                end
                if internal and hdrDep then
                    quoteDirs[#quoteDirs + 1] = util.join(hdrDep.prefix, internal.root, dir)
                end
                sources[#sources + 1] = p
            end
        end
        for _, sub in ipairs(internal and hdrDep and internal.include_subdirs or {}) do
            incDirs[#incDirs + 1] = util.join(hdrDep.prefix, internal.root, sub)
        end
        return sources, incDirs, quoteDirs
    end

    -- True for an atom that consists of the port's own files alone: there is nothing to fetch for it.
    local function needs_no_upstream(spec)
        if #(spec.sources or {}) == 0 or spec.patch_file or spec.use_patched_xxhash then return false end
        for _, e in ipairs(spec.sources) do
            if type(e) ~= "table" or not e.file then return false end
        end
        return true
    end

    -- Family patch files sit outside the microkernel's family fingerprint (`_common.lua`, `atoms.yaml`,
    -- `platform_macros.yaml`, `facts.yaml`). `resolve_inputs` returns this list as `digests`, the one field that enters
    -- the build key, so that an edited patch rebuilds the atoms cut by it.
    function M.patch_digests(ctx, ...)
        local seen, out = {}, {}
        for i = 1, select("#", ...) do
            for _, e in ipairs((select(i, ...)) or {}) do
                local rel = type(e) == "table" and (e.patch or e.file) or nil
                if rel and not seen[rel] then
                    seen[rel] = true
                    local txt = (ctx.fs or fs).read(util.join(M.family_dir_for(ctx), rel))
                    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(rel)) end
                    out[#out + 1] = rel .. ":" .. util.short_hash(txt, 32)
                end
            end
        end
        return out
    end

    -- `include/<dir>/<atom>.h`: the C/C++ entry point for an atom whose upstream headers are private. `defines` are the
    -- macros the upstream headers need to declare what the atom was built with. `atom_header_prologue` names private
    -- headers that have to come before everything else (config.h), `atom_header_includes` the standard headers that must
    -- not be read for the first time inside `extern "C"`.
    local function atom_header_text(internal, name, h)
        local guard = ("GCPKG_" .. internal.atom_header_dir .. "_" .. name .. "_H"):upper():gsub("[^A-Z0-9]", "_")
        local lines = { "#ifndef " .. guard, "#define " .. guard }
        local function private(path) lines[#lines + 1] = '#include "../../' .. internal.root .. "/" .. path .. '"' end
        for _, path in ipairs(internal.atom_header_prologue or {}) do private(path) end
        for _, d in ipairs(h.defines or {}) do
            lines = util.concat(lines, { "#ifndef " .. d, "#  define " .. d, "#endif" })
        end
        for _, std in ipairs(internal.atom_header_includes or { "limits.h", "stddef.h", "stdint.h", "stdio.h", "stdlib.h", "string.h" }) do
            lines[#lines + 1] = "#include <" .. std .. ">"
        end
        lines = util.concat(lines, { "#ifdef __cplusplus", 'extern "C" {', "#endif" })
        for _, path in ipairs(h.paths or { h.path }) do private(path) end
        return table.concat(util.concat(lines, { "#ifdef __cplusplus", "}", "#endif", "#endif /* " .. guard .. " */", "" }), "\n")
    end

    -- Files that `headers.internal` adds to the L0 headers atom, as `{ dst, src?, patch?, content? }` (dst below the prefix):
    -- `files` mirrors private upstream headers under `root`, `generated` adds text files there, `templates` renders an
    -- upstream template with the platform table `template_macros.<macros>` (over it the values of `feature_macros.<feature>
    -- .<macros>` for active features, below it `template_defaults.<macros>`; `autoheader: true` marks a config.h.in), and
    -- `atom_headers` gives single atoms a public `include/<atom_header_dir>/<atom>.h` (`<path>` or `{ path: <path>,
    -- paths: [...], defines: [...] }`). `when:` limits an entry to some platforms; a template with `patch` is patched before
    -- it is rendered.
    local function internal_header_plan(ctx, macros)
        local internal, plan = (macros.headers or {}).internal, {}
        if type(internal) ~= "table" then return plan end
        for _, entry in ipairs(internal.files or {}) do
            local e = (type(entry) == "table") and entry or { src = entry }
            if matches_when(e.when, ctx, macros) then
                plan[#plan + 1] = { dst = util.join(internal.root, e.path or e.src), src = e.src, patch = e.patch }
            end
        end
        for _, t in ipairs(internal.templates or {}) do
            if matches_when(t.when, ctx, macros) then
                plan[#plan + 1] = { dst = util.join(internal.root, t.path), template = t.src, macros = t.macros, patch = t.patch, autoheader = t.autoheader }
            end
        end
        for _, g in ipairs(internal.generated or {}) do
            if matches_when(g.when, ctx, macros) then
                plan[#plan + 1] = { dst = util.join(internal.root, g.path), content = g.content }
            end
        end
        for _, name in ipairs(util.keys(internal.atom_headers or {})) do
            local h = internal.atom_headers[name]
            if type(h) ~= "table" then h = { path = h } end
            if matches_when(h.when, ctx, macros) then
                plan[#plan + 1] = {
                    dst = util.join("include", internal.atom_header_dir, name .. ".h"),
                    content = atom_header_text(internal, name, h),
                }
            end
        end
        return plan
    end

    -- Shared atomic family helper: build L0 public headers (+ optional generated config.h + license).
    function M.build_headers(ctx, macros)
        local depsCfg = macros.deps or {}
        local hdrCfg = macros.headers or {}
        local recipe = ctx.use(depsCfg.recipe)
        local ver = tostring(ctx.version or macros.version)
        M.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
        local src = recipe.acquire_source(ctx)
        local incDir = util.join(ctx.prefix, "include")
        ctx.fs.mkdirs(incDir)
        if hdrCfg.source_header and hdrCfg.install_header then
            local srcH = util.join(src, hdrCfg.source_header)
            assert(ctx.fs.isfile(srcH), tostring(ctx.port_id or ctx.name) .. ": missing " .. tostring(srcH))
            local dstH = util.join(incDir, hdrCfg.install_header)
            ctx.fs.mkdirs(util.dirname(dstH))
            ctx.fs.copy(srcH, dstH)
        end
        -- Trees first: a single file may replace a member of a tree by its patched copy.
        for _, entry in ipairs(hdrCfg.trees or {}) do
            local relSrc = type(entry) == "table" and entry.src or entry
            local relDst = type(entry) == "table" and (entry.dst or "") or ""
            local p = util.join(src, relSrc)
            if ctx.fs.isdir(p) then
                local dst = (relDst ~= "" and relDst ~= ".") and util.join(incDir, relDst) or incDir
                ctx.fs.mkdirs(dst)
                ctx.fs.copy_tree(p, dst)
            end
        end
        for _, entry in ipairs(hdrCfg.files or {}) do
            local relSrc = type(entry) == "table" and entry.src or entry
            local relDst = type(entry) == "table" and (entry.dst or util.basename(relSrc)) or entry
            local p = util.join(src, relSrc)
            if type(entry) == "table" and entry.patch then
                patch_family_file(ctx, src, relSrc, util.join(incDir, relDst), entry.patch)
            elseif ctx.fs.isfile(p) then
                local dst = util.join(incDir, relDst)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.copy(p, dst)
            end
        end
        if type(hdrCfg.arch_files) == "table" then
            local prof = tc and tc.target_profile(ctx.target_facts) or { arch = (ctx.target_facts and ctx.target_facts.arch) or "x86_64" }
            local afList = hdrCfg.arch_files[prof.arch] or hdrCfg.arch_files.default or {}
            for _, entry in ipairs(afList) do
                local relSrc = type(entry) == "table" and entry.src or entry
                local relDst = type(entry) == "table" and (entry.dst or util.basename(relSrc)) or entry
                local p = util.join(src, relSrc)
                assert(ctx.fs.isfile(p), tostring(ctx.port_id or ctx.name) .. ": missing arch header " .. tostring(p))
                local dst = util.join(incDir, relDst)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.copy(p, dst)
            end
        end
        local cfgList = {}
        if type(hdrCfg.config_h) == "table" then cfgList[#cfgList + 1] = hdrCfg.config_h end
        for _, ch in ipairs(hdrCfg.config_headers or {}) do cfgList[#cfgList + 1] = ch end
        if #cfgList > 0 then
            local prof = tc and tc.target_profile(ctx.target_facts) or { os = (ctx.target_facts and ctx.target_facts.os) or "linux", arch = (ctx.target_facts and ctx.target_facts.arch) or "x86_64", posix = true }
            for _, ch in ipairs(cfgList) do
                local resolved = M.resolve_platform_macros(ch.macros or {}, prof, { VERSION = ver })
                M.render_config_h({
                    output = util.join(incDir, ch.filename),
                    guard = ch.guard,
                    template = ch.template and util.join(src, ch.template) or nil,
                    macros = resolved,
                })
            end
        end
        local internal, tables, inserts = hdrCfg.internal or {}, {}, {}
        local function template_table(name)
            if tables[name] then return tables[name] end
            local prof = tc.target_profile(ctx.target_facts)
            local def = (internal.template_macros or {})[name]
            if not def then error("E_PORT_MISSING_DATA_YAML: template_macros." .. tostring(name)) end
            tables[name] = M.resolve_platform_macros(def, prof)
            for _, feat in ipairs(util.keys(internal.feature_macros or {})) do
                if ctx.active_features and ctx.active_features[feat] then
                    for k, v in pairs(M.resolve_platform_macros(internal.feature_macros[feat][name] or {}, prof)) do tables[name][k] = v end
                end
            end
            return tables[name]
        end
        for key, rel in pairs(internal.template_inserts or {}) do
            local txt = assert(ctx.fs.read(util.join(src, rel)), tostring(ctx.port_id or ctx.name) .. ": missing " .. rel)
            inserts[key] = txt:gsub("\n$", "")
        end
        for _, e in ipairs(internal_header_plan(ctx, macros)) do
            local dst = util.join(ctx.prefix, e.dst)
            ctx.fs.mkdirs(util.dirname(dst))
            if e.template then
                local tpl = util.join(src, e.template)
                assert(ctx.fs.isfile(tpl), tostring(ctx.port_id or ctx.name) .. ": missing template " .. tpl)
                if e.patch then
                    tpl = patch_family_file(ctx, src, e.template, util.join(ctx.build_dir, "patched_src", e.template), e.patch)
                end
                M.render_config_h({
                    output = dst, template = tpl, macros = template_table(e.macros), strict = true, autoheader = e.autoheader,
                    defaults = (internal.template_defaults or {})[e.macros], inserts = inserts,
                })
            elseif e.patch then
                patch_family_file(ctx, src, e.src, dst, e.patch)
            elseif e.src then
                local p = util.join(src, e.src)
                assert(ctx.fs.isfile(p), tostring(ctx.port_id or ctx.name) .. ": missing private header " .. p)
                ctx.fs.copy(p, dst)
            else
                ctx.fs.write(dst, e.content)
            end
        end
        if hdrCfg.license_src and hdrCfg.license_dst then
            local lic = util.join(src, hdrCfg.license_src)
            if ctx.fs.isfile(lic) then
                local licDst = util.join(ctx.prefix, hdrCfg.license_dst)
                ctx.fs.mkdirs(util.dirname(licDst))
                ctx.fs.copy(lic, licDst)
            end
        end
        if hdrCfg.cmake_package and hdrCfg.cmake_target then
            M.write_cmake_config({
                prefix = ctx.prefix,
                package = hdrCfg.cmake_package,
                target = hdrCfg.cmake_target,
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
        end
        if hdrCfg.pc_name then
            M.write_pc({
                prefix = ctx.prefix,
                name = hdrCfg.pc_name,
                description = hdrCfg.pc_description or hdrCfg.pc_name,
                version = ver,
                libs = {},
            })
        end
        local incs = { incDir }
        for _, sub in ipairs(hdrCfg.extra_include_subdirs or {}) do
            incs[#incs + 1] = util.join(incDir, sub)
        end
        return {
            scope = "store",
            portable = true,
            includes = util.uniq(incs),
            cmake_dirs = hdrCfg.cmake_package and { util.join(ctx.prefix, "lib", "cmake", hdrCfg.cmake_package) } or {},
            pkgconfig_dirs = hdrCfg.pc_name and { util.join(ctx.prefix, "lib", "pkgconfig") } or {},
            exports_link_artifacts = false,
        }
    end

    -- Shared atomic family helper: formal_install for L0 public headers.
    function M.formal_headers(ctx, macros)
        local depsCfg = macros.deps or {}
        local hdrCfg = macros.headers or {}
        local src = macros.source or {}
        ctx.use(depsCfg.recipe)
        if depsCfg.http_tar then ctx.use(depsCfg.http_tar) end
        if src.url then
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
        end
        local incDir = util.join(ctx.prefix, "include")
        ctx.fs.mkdirs(incDir)
        local written = {}
        if hdrCfg.install_header then
            local dst = util.join(incDir, hdrCfg.install_header)
            ctx.fs.mkdirs(util.dirname(dst))
            ctx.fs.write(dst, tostring(hdrCfg.formal_stub or ""))
            written[#written + 1] = hdrCfg.install_header
        end
        for _, entry in ipairs(hdrCfg.files or {}) do
            local relDst = type(entry) == "table" and (entry.dst or util.basename(entry.src)) or entry
            if type(entry) == "table" and entry.patch then M.read_family_yaml(ctx, entry.patch) end
            local dst = util.join(incDir, relDst)
            ctx.fs.mkdirs(util.dirname(dst))
            ctx.fs.write(dst, tostring(hdrCfg.formal_stub or ""))
            written[#written + 1] = relDst
        end
        for _, entry in ipairs(hdrCfg.trees or {}) do
            local relDst = type(entry) == "table" and (entry.stub or entry.dst or entry.src) or entry
            if type(relDst) == "string" and relDst ~= "" then
                local stubPath = relDst:match("%.[hH][pPxX]*$") and relDst or util.join(relDst, "_formal_stub.hpp")
                local dst = util.join(incDir, stubPath)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.write(dst, tostring(hdrCfg.formal_stub or ""))
                written[#written + 1] = stubPath
            end
        end
        if type(hdrCfg.arch_files) == "table" then
            local archName = (ctx.target_facts and ctx.target_facts.arch) or ((macros.abi_defaults or {}).default_arch) or "x86_64"
            for _, entry in ipairs(hdrCfg.arch_files[archName] or hdrCfg.arch_files.default or {}) do
                local relDst = type(entry) == "table" and (entry.dst or util.basename(entry.src)) or entry
                local dst = util.join(incDir, relDst)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.write(dst, tostring(hdrCfg.formal_stub or ""))
                written[#written + 1] = relDst
            end
        end
        if type(hdrCfg.config_h) == "table" and hdrCfg.config_h.filename then
            local dst = util.join(incDir, hdrCfg.config_h.filename)
            ctx.fs.mkdirs(util.dirname(dst))
            ctx.fs.write(dst, tostring(hdrCfg.formal_stub or "/* formal config.h */\n"))
            written[#written + 1] = hdrCfg.config_h.filename
        end
        for _, ch in ipairs(hdrCfg.config_headers or {}) do
            if type(ch) == "table" and ch.filename then
                local dst = util.join(incDir, ch.filename)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.write(dst, tostring(hdrCfg.formal_stub or "/* formal config header */\n"))
                written[#written + 1] = ch.filename
            end
        end
        for _, e in ipairs(internal_header_plan(ctx, macros)) do
            if e.patch then M.read_family_yaml(ctx, e.patch) end
            local dst = util.join(ctx.prefix, e.dst)
            ctx.fs.mkdirs(util.dirname(dst))
            ctx.fs.write(dst, e.content or tostring(hdrCfg.formal_stub or ""))
            written[#written + 1] = "../" .. e.dst
        end
        ctx.intent.record("source.extract", "include", {
            version = ctx.version or macros.version,
            files = written,
            sha256 = src.sha256,
        }, "ok")
        local finalInc = util.join(ctx.final_prefix, "include")
        local incs = { finalInc }
        for _, sub in ipairs(hdrCfg.extra_include_subdirs or {}) do
            incs[#incs + 1] = util.join(finalInc, sub)
        end
        return {
            scope = "store",
            portable = true,
            includes = util.uniq(incs),
            exports_link_artifacts = false,
        }
    end

    local function collect_atom_dep_specs(ctx, macros, spec)
        local list = active_dep_specs(ctx, macros, spec.atom_deps)
        for _, fd in ipairs(active_dep_specs(ctx, macros, spec.feature_deps)) do list[#list + 1] = fd end
        return list
    end

    -- Libraries that the direct dependencies in `linkLibs` need in turn, i.e. the `visibility: public` closure of the
    -- port. A static archive does not record what it calls, so whatever is linked for good (shared library,
    -- executable) has to name them as well. `linked` holds archives that already went into the output.
    -- A name without an owner is an error for the linkers of macOS and Windows. ELF linkers let it pass, and the library
    -- cannot be loaded later on.
    local function no_undefined_flags(prof)
        if prof.os == "macos" or prof.os == "darwin" or prof.os == "windows" then return {} end
        return { "-Wl,-z,defs" }
    end

    -- The run-time search path needs the prefixes of shared libraries only; a static library is part of the file already.
    -- An entry for each of a few hundred static atoms would make the loader search them all on every start.
    local function add_rpath_key(depKeys, d, lib)
        if d.key and lib and not lib:match("%.a$") then depKeys[#depKeys + 1] = d.key end
    end

    local function add_indirect_libs(ctx, macros, prof, linkLibs, depKeys, linked)
        local seen, indirect, whole = {}, {}, {}
        for _, a in pairs(macros.atoms or {}) do
            if a.whole_archive then whole[a.lib_name] = true end
        end
        for _, l in ipairs(linkLibs) do seen[l] = true end
        for _, l in ipairs(linked or {}) do seen[l] = true end
        for _, dm in ipairs(type(ctx.all_deps) == "function" and ctx.all_deps() or {}) do
            local lp = dm.exports_link_artifacts ~= false and #(dm.libs or {}) > 0
                and M.find_dep_lib(dm, dm.libs, { fs = ctx.fs }) or nil
            local arg = lp and whole[dm.libs[1]] and whole_archive_flag(prof.os, lp) or lp
            if lp and not (seen[lp] or seen[arg]) then
                seen[lp] = true
                linkLibs[#linkLibs + 1] = arg
                indirect[#indirect + 1] = lp
                if dm.key and dm.scope ~= "system" and not lp:match("%.a$") then depKeys[#depKeys + 1] = dm.key end
            end
        end
        return indirect
    end

    -- `macros.config_h`: the family's private config.h, rendered into the build directory of each compiling port.
    local function render_private_config(ctx, macros, prof, src)
        local cfgH = macros.config_h
        if type(cfgH) ~= "table" or not cfgH.filename then return nil end
        local genInc = util.join(ctx.build_dir, "gen_inc")
        M.render_config_h({
            output = util.join(genInc, cfgH.filename),
            guard = cfgH.guard,
            template = cfgH.template and util.join(src, cfgH.template) or nil,
            macros = M.resolve_platform_macros(cfgH.macros or {}, prof),
        })
        return genInc
    end

    -- `sys_libs: { <os>: [names], default: [names] }`: libraries of the platform itself (`m`, `ws2_32`). They are named
    -- in the exported metadata and on every final link line; there is no port behind them.
    local function system_libs(spec, prof)
        local byOs = spec.sys_libs or {}
        return byOs[prof.os] or byOs.default or {}
    end

    -- A shared atom contains the static sibling atoms below it, and needs the system libraries those declare.
    local function static_dep_sys_libs(ctx, macros, prof)
        local byLib, out = {}, {}
        for _, a in pairs(macros.atoms or {}) do byLib[a.lib_name] = a end
        for _, dm in ipairs(type(ctx.all_deps) == "function" and ctx.all_deps() or {}) do
            local a = byLib[(dm.libs or {})[1] or ""]
            if a and dm.linkage ~= "shared" then out = util.concat(out, system_libs(a, prof)) end
        end
        return out
    end

    -- Shared atomic family helper: build a single functional-point C/C++ atom.
    function M.build_atom(ctx, macros, atomName, spec)
        local depsCfg = macros.deps or {}
        local hdrCfg = macros.headers or {}
        local recipe = ctx.use(depsCfg.recipe)
        local cTc = ctx.use(depsCfg.c_toolchain)
        local prof = cTc.target_profile(ctx.target_facts)
        local ver = tostring(ctx.version or macros.version)
        M.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = needs_no_upstream(spec) and ctx.build_dir or recipe.acquire_source(ctx)
        local hdrDep = depsCfg.headers and assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers)) or nil
        local hdrIncs = hdrDep and ((hdrDep.includes and #hdrDep.includes > 0) and util.deepcopy(hdrDep.includes) or { util.join(hdrDep.prefix, "include") }) or {}

        local incDirs, defines, cflags, sources, quoteDirs = {}, {}, {}, {}, nil
        for _, d in ipairs(spec.defines or {}) do defines[#defines + 1] = d end
        append_feature_defines(defines, ctx, spec)
        if type(macros.defines) == "table" then
            for _, d in ipairs(macros.defines.base or {}) do defines[#defines + 1] = d end
            if type(macros.defines[prof.os]) == "table" then
                for _, d in ipairs(macros.defines[prof.os]) do defines[#defines + 1] = d end
            end
        end

        incDirs[1] = render_private_config(ctx, macros, prof, src)

        local patchRel = spec.patch_file or (spec.use_patched_xxhash and macros.files and macros.files.split_patch) or nil
        if patchRel then
            local workSrc = util.join(ctx.build_dir, "patched_src")
            ctx.fs.mkdirs(workSrc)
            local patchDoc = M.read_family_yaml(ctx, patchRel)
            local srcH = util.join(src, patchDoc.source_file)
            local dstH = util.join(workSrc, patchDoc.source_file)
            M.patch_file_anchors(srcH, dstH, patchDoc.rules or {}, { port = ctx.name })
            for _, extraF in ipairs(patchDoc.extra_copy_files or {}) do
                local ep = util.join(src, extraF)
                if ctx.fs.isfile(ep) then ctx.fs.copy(ep, util.join(workSrc, extraF)) end
            end
            local tuPath = util.join(workSrc, atomName .. ".c")
            ctx.fs.write(tuPath, table.concat(patchDoc.tu_lines or {}, "\n") .. "\n")
            sources[#sources + 1] = tuPath
            incDirs[#incDirs + 1] = workSrc
        else
            local srcIncs
            sources, srcIncs, quoteDirs = resolve_sources(ctx, macros, spec.sources, src, hdrDep)
            for _, d in ipairs(srcIncs) do incDirs[#incDirs + 1] = d end
            for _, sub in ipairs(spec.include_subdirs or macros.include_subdirs or {}) do
                incDirs[#incDirs + 1] = (sub == "." or sub == "") and src or util.join(src, sub)
            end
            if #(spec.include_subdirs or macros.include_subdirs or {}) == 0 then
                incDirs[#incDirs + 1] = src
            end
        end
        for _, hi in ipairs(hdrIncs) do incDirs[#incDirs + 1] = hi end

        local linkLibs, depKeys, findDeps, linkTargets, pcRequires = {}, {}, {}, {}, {}
        if hdrDep and hdrCfg.cmake_package and hdrCfg.cmake_target then
            findDeps[#findDeps + 1] = { package = hdrCfg.cmake_package, key = hdrDep.key, target = hdrCfg.cmake_target }
            linkTargets[#linkTargets + 1] = hdrCfg.cmake_target
        end
        if hdrCfg.pc_name then pcRequires[#pcRequires + 1] = hdrCfg.pc_name end

        for _, depSpec in ipairs(collect_atom_dep_specs(ctx, macros, spec)) do
            local d = assert(ctx.dep(depSpec.id), "missing dependency " .. tostring(depSpec.id))
            -- `include_first`: this library's header must win over a namesake of the family. On file systems that ignore
            -- case, libb2's <blake2.h> is also 7-Zip's C/Blake2.h.
            for i, inc in ipairs(d.includes or {}) do table.insert(incDirs, depSpec.include_first and i or (#incDirs + 1), inc) end
            for _, def in ipairs(depSpec.defines or {}) do defines[#defines + 1] = def end
            if depSpec.lib then
                local lp = assert(M.find_dep_lib(d, { depSpec.lib }, { fs = ctx.fs }), "missing library for " .. tostring(depSpec.id))
                linkLibs[#linkLibs + 1] = depSpec.whole_archive and whole_archive_flag(prof.os, lp) or lp
                add_rpath_key(depKeys, d, lp)
            end
            if depSpec.cmake_package and depSpec.cmake_target then
                findDeps[#findDeps + 1] = { package = depSpec.cmake_package, key = d.key, target = depSpec.cmake_target }
                linkTargets[#linkTargets + 1] = depSpec.cmake_target
            end
            if depSpec.pc_name then pcRequires[#pcRequires + 1] = depSpec.pc_name end
        end
        if isShared then
            add_indirect_libs(ctx, macros, prof, linkLibs, depKeys)
            linkLibs = util.concat(linkLibs, no_undefined_flags(prof))
        end
        local sysLibs = system_libs(spec, prof)
        if isShared then
            for _, l in ipairs(util.uniq(util.concat(sysLibs, static_dep_sys_libs(ctx, macros, prof)))) do linkLibs[#linkLibs + 1] = "-l" .. l end
        end
        for _, l in ipairs(sysLibs) do linkTargets[#linkTargets + 1] = l end

        if isShared and prof.os == "windows" and macros.cflags and macros.cflags.windows_shared_define then
            defines[#defines + 1] = macros.cflags.windows_shared_define
        end
        if prof.os ~= "windows" then
            for _, f in ipairs((macros.cflags and macros.cflags.posix) or {}) do cflags[#cflags + 1] = f end
            -- e.g. `-fvisibility=hidden`: static atoms are link inputs of the assembled shared library, whose exports
            -- must stay those of upstream. A shared atom keeps its symbols visible.
            local byLinkage = isShared and "posix_shared" or "posix_static"
            for _, f in ipairs((macros.cflags and macros.cflags[byLinkage]) or {}) do cflags[#cflags + 1] = f end
        else
            for _, f in ipairs((macros.cflags and macros.cflags.windows) or {}) do cflags[#cflags + 1] = f end
        end
        for _, f in ipairs(spec.cflags or {}) do cflags[#cflags + 1] = f end

        local langs = spec.languages or macros.languages or "C"
        local sover = tostring((macros.abi_defaults and macros.abi_defaults.soversion) or "0")
        M.build_atomic_lib(ctx, {
            lib_name = spec.lib_name,
            version = ver,
            soversion = sover,
            shared = isShared,
            languages = langs,
            sources = sources,
            include_dirs = util.uniq(incDirs),
            quote_dirs = quoteDirs,
            defines = defines,
            cflags = cflags,
            link_libs = linkLibs,
            dep_keys = depKeys,
        })

        return M.export_lib_metadata(ctx, prof, macros, {
            lib_name = spec.lib_name,
            cmake_package = spec.cmake_package,
            cmake_target = spec.cmake_target,
            pc_name = spec.pc_name,
            pc_description = spec.pc_description,
            pc_requires = pcRequires,
            sys_libs = sysLibs,
            version = ver,
            soversion = sover,
            shared = isShared,
            whole_archive = spec.whole_archive,
            hdr_incs = hdrIncs,
            find_deps = findDeps,
            link_libraries = linkTargets,
        })
    end

    -- Shared atomic family helper: formal_install for a single C/C++ atom.
    function M.formal_atom(ctx, macros, atomName, spec)
        local depsCfg = macros.deps or {}
        local src = (not needs_no_upstream(spec)) and macros.source or {}
        local art = macros.artifacts or {}
        local defs = macros.abi_defaults or {}
        ctx.use(depsCfg.recipe)
        ctx.use(depsCfg.c_toolchain)
        ctx.use(depsCfg.cc)
        if depsCfg.http_tar and src.url then ctx.use(depsCfg.http_tar) end
        local hdrDep = depsCfg.headers and assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers)) or nil
        for _, depSpec in ipairs(collect_atom_dep_specs(ctx, macros, spec)) do
            assert(ctx.dep(depSpec.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depSpec.id))
        end
        local patchRel = spec.patch_file or (spec.use_patched_xxhash and macros.files and macros.files.split_patch) or nil
        if patchRel then M.read_family_yaml(ctx, patchRel) end
        for _, e in ipairs(spec.sources or {}) do
            if type(e) == "table" and e.patch then
                patchRel = e.patch
                M.read_family_yaml(ctx, patchRel)
            elseif type(e) == "table" and e.file then
                assert(ctx.fs.isfile(util.join(M.family_dir_for(ctx), e.file)), "E_PORT_MISSING_DATA_YAML: missing " .. tostring(e.file))
            end
        end
        if src.url then
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
        end
        local isShared = ctx.active_features and ctx.active_features.shared == true
        local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
        local libPrefix = M.lookup_by_os(art.static_lib_prefix_by_os, osName)
        local libExt = isShared and M.lookup_by_os(art.shared_lib_ext_by_os, osName) or M.lookup_by_os(art.static_lib_ext_by_os, osName)
        local libFile = libPrefix .. spec.lib_name .. libExt
        local libDir = util.join(ctx.prefix, "lib")
        ctx.fs.mkdirs(libDir)
        ctx.fs.write(util.join(libDir, libFile), isShared and tostring(art.formal_shared_marker) or (tostring(art.formal_archive_header) .. "-- formal atom: " .. atomName .. "\n"))
        ctx.intent.record("atomic.compile", "lib/" .. libFile, {
            atom = atomName,
            sources = spec.sources or {},
            patched = (patchRel ~= nil),
            defines = spec.defines or {},
            shared = isShared,
        }, "ok")
        local langs = tostring(spec.languages or macros.languages or "C")
        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = util.deepcopy((hdrDep and hdrDep.includes) or {}),
            libdirs = { util.join(ctx.final_prefix, "lib") },
            libs = { spec.lib_name },
            abi_requirements = M.formal_abi_for(ctx, macros, langs:find("CXX", 1, true) ~= nil),
        }
    end

    local function collect_assembled_atom_specs(ctx, asmCfg, macros)
        local list = active_dep_specs(ctx, macros, asmCfg.atoms or asmCfg.base_atoms)
        local af = ctx.active_features or {}
        if af.dispatch and asmCfg.dispatch_atom then
            for _, d in ipairs(active_dep_specs(ctx, macros, { asmCfg.dispatch_atom })) do list[#list + 1] = d end
        end
        for _, fa in ipairs(active_dep_specs(ctx, macros, asmCfg.feature_atoms)) do list[#list + 1] = fa end
        return list
    end

    -- Shared atomic family helper: thin-assemble standard library from pre-built static atoms.
    function M.build_assembled_lib(ctx, macros, cfgKey)
        local depsCfg = macros.deps or {}
        local hdrCfg = macros.headers or {}
        local asmCfg = assert(macros[cfgKey], "platform_macros.yaml missing section '" .. tostring(cfgKey) .. "'")
        ctx.use(depsCfg.recipe)
        local cTc = ctx.use(depsCfg.c_toolchain)
        local prof = cTc.target_profile(ctx.target_facts)
        local ver = tostring(ctx.version or macros.version)
        local isShared = ctx.active_features and ctx.active_features.shared == true
        local hdrDep = depsCfg.headers and assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers)) or nil
        local hdrIncs = hdrDep and ((hdrDep.includes and #hdrDep.includes > 0) and util.deepcopy(hdrDep.includes) or { util.join(hdrDep.prefix, "include") }) or {}

        local archives, extLinkLibs, depKeys = {}, {}, {}
        for _, sp in ipairs(collect_assembled_atom_specs(ctx, asmCfg, macros)) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. tostring(sp.id))
            local arc = assert(M.find_dep_lib(d, { sp.lib }, { static_only = true, fs = ctx.fs }),
                "missing static archive for " .. tostring(sp.id))
            archives[#archives + 1] = arc
        end
        local findDeps, linkTargets, pcRequires = {}, {}, {}
        if hdrDep and hdrCfg.cmake_package and hdrCfg.cmake_target then
            findDeps[#findDeps + 1] = { package = hdrCfg.cmake_package, key = hdrDep.key, target = hdrCfg.cmake_target }
            linkTargets[#linkTargets + 1] = hdrCfg.cmake_target
        end
        if hdrCfg.pc_name then pcRequires[#pcRequires + 1] = hdrCfg.pc_name end
        local isElf = (prof.os ~= "macos" and prof.os ~= "darwin" and prof.os ~= "windows")
        for _, ed in ipairs(active_dep_specs(ctx, macros, asmCfg.external_deps)) do
            local d = assert(ctx.dep(ed.id), "missing external dependency " .. tostring(ed.id))
            local lp = ed.lib and M.find_dep_lib(d, { ed.lib }, { fs = ctx.fs }) or nil
            if lp then extLinkLibs[#extLinkLibs + 1] = lp end
            add_rpath_key(depKeys, d, lp)
            if isShared and lp and lp:match("%.a$") then
                -- The archive becomes part of the shared library: consumers need no link edge, and its symbols
                -- must not join the library's exports.
                if isElf then extLinkLibs[#extLinkLibs + 1] = "-Wl,--exclude-libs," .. util.basename(lp) end
            else
                if ed.cmake_package and ed.cmake_target then
                    findDeps[#findDeps + 1] = { package = ed.cmake_package, key = d.key, target = ed.cmake_target }
                    linkTargets[#linkTargets + 1] = ed.cmake_target
                end
                if ed.pc_name then pcRequires[#pcRequires + 1] = ed.pc_name end
            end
        end
        for _, lp in ipairs(isShared and add_indirect_libs(ctx, macros, prof, extLinkLibs, depKeys, archives) or {}) do
            if isElf and lp:match("%.a$") then extLinkLibs[#extLinkLibs + 1] = "-Wl,--exclude-libs," .. util.basename(lp) end
        end
        if isShared then extLinkLibs = util.concat(extLinkLibs, no_undefined_flags(prof)) end

        -- Upstream's linker version script: names the exported symbols and their versions. The L0 headers atom ships it
        -- below `headers.internal.root`, because an assembled library has no source tree of its own.
        if isShared and isElf and asmCfg.version_script then
            local vs = util.join(hdrDep.prefix, hdrCfg.internal.root, asmCfg.version_script)
            assert(ctx.fs.isfile(vs), tostring(ctx.port_id) .. ": missing version script " .. vs)
            extLinkLibs[#extLinkLibs + 1] = "-Wl,--version-script," .. vs
            for _, f in ipairs(type(cTc.linker_flags) == "function" and cTc.linker_flags() or {}) do
                -- lld rejects entries for symbols that this configuration does not build, GNU ld ignores them.
                if tostring(f):find("lld", 1, true) then extLinkLibs[#extLinkLibs + 1] = "-Wl,--undefined-version" end
            end
        end

        -- Upstream's module definition file (`EXPORTS`) says what the DLL exports. The other linkers get the same names in
        -- their own form. It is shipped like the version script.
        if isShared and asmCfg.def_file then
            local def = util.join(hdrDep.prefix, hdrCfg.internal.root, asmCfg.def_file)
            local txt = assert(ctx.fs.read(def), tostring(ctx.port_id) .. ": missing module definition file " .. def)
            if prof.os == "windows" then
                extLinkLibs[#extLinkLibs + 1] = "-Wl,/DEF:" .. def
            else
                local names = {}
                for line in (txt:gsub("\r", ""):match("EXPORTS[^\n]*\n(.*)") or ""):gmatch("[^\n]+") do
                    names[#names + 1] = line:match("^%s*([%a_][%w_]*)")
                end
                assert(#names > 0, tostring(ctx.port_id) .. ": no exports in " .. def)
                local list = util.join(ctx.build_dir, asmCfg.lib_name .. ".exports")
                if isElf then
                    ctx.fs.write(list, "{\n  global: " .. table.concat(names, "; ") .. ";\n  local: *;\n};\n")
                    extLinkLibs[#extLinkLibs + 1] = "-Wl,--version-script," .. list
                else
                    ctx.fs.write(list, "_" .. table.concat(names, "\n_") .. "\n")
                    extLinkLibs[#extLinkLibs + 1] = "-Wl,-exported_symbols_list," .. list
                end
            end
        end

        local sysLibs = system_libs(asmCfg, prof)
        for _, l in ipairs(sysLibs) do
            if isShared then extLinkLibs[#extLinkLibs + 1] = "-l" .. l else linkTargets[#linkTargets + 1] = l end
        end

        -- §7.0.3 glue: the few lines that exist only because the atoms are together, such as a table of linked modules.
        local glue, glueIncs = {}, {}
        for _, g in ipairs(asmCfg.glue or {}) do
            local p = util.join(ctx.build_dir, "glue_src", g.name)
            ctx.fs.mkdirs(util.dirname(p))
            ctx.fs.write(p, g.content)
            glue[#glue + 1] = p
        end
        if #glue > 0 then
            glueIncs = util.concat(hdrIncs)
            local internal = hdrCfg.internal
            for _, sub in ipairs(internal and internal.include_subdirs or {}) do
                glueIncs[#glueIncs + 1] = util.join(hdrDep.prefix, internal.root, sub)
            end
        end

        local langs = asmCfg.languages or macros.languages or "C"
        local sover = tostring(asmCfg.soversion or (macros.abi_defaults and macros.abi_defaults.soversion) or "0")
        M.assemble_library(ctx, {
            lib_name = asmCfg.lib_name,
            glue_sources = glue,
            include_dirs = glueIncs,
            defines = #glue > 0 and util.concat((macros.defines or {}).base or {}, (macros.defines or {})[prof.os] or {}) or nil,
            atom_archives = archives,
            link_libs = extLinkLibs,
            dep_keys = depKeys,
            shared = isShared,
            version = ver,
            soversion = sover,
            languages = langs,
        })

        return M.export_lib_metadata(ctx, prof, macros, {
            lib_name = asmCfg.lib_name,
            cmake_package = asmCfg.cmake_package,
            cmake_target = asmCfg.cmake_target,
            pc_name = asmCfg.pc_name,
            pc_description = asmCfg.pc_description,
            pc_requires = pcRequires,
            sys_libs = (not isShared) and sysLibs or nil,
            version = ver,
            soversion = sover,
            shared = isShared,
            -- whoever links the shared library calls its interface, and then has all of it
            whole_archive = asmCfg.whole_archive and not isShared,
            hdr_incs = hdrIncs,
            find_deps = findDeps,
            link_libraries = linkTargets,
        })
    end

    -- Shared atomic family helper: formal_install for thin-assembled standard library (source mode).
    function M.formal_assembled_lib(ctx, macros, cfgKey)
        local depsCfg = macros.deps or {}
        local asmCfg = assert(macros[cfgKey], "platform_macros.yaml missing section '" .. tostring(cfgKey) .. "'")
        local art = macros.artifacts or {}
        local defs = macros.abi_defaults or {}
        ctx.use(depsCfg.recipe)
        ctx.use(depsCfg.c_toolchain)
        ctx.use(depsCfg.cc)
        local hdrDep = depsCfg.headers and assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers)) or nil
        local atomSpecs = collect_assembled_atom_specs(ctx, asmCfg, macros)
        for _, sp in ipairs(atomSpecs) do
            assert(ctx.dep(sp.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(sp.id))
        end
        for _, ed in ipairs(active_dep_specs(ctx, macros, asmCfg.external_deps)) do
            assert(ctx.dep(ed.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(ed.id))
        end
        local isShared = ctx.active_features and ctx.active_features.shared == true
        local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
        local libPrefix = M.lookup_by_os(art.static_lib_prefix_by_os, osName)
        local libExt = isShared and M.lookup_by_os(art.shared_lib_ext_by_os, osName) or M.lookup_by_os(art.static_lib_ext_by_os, osName)
        local libFile = libPrefix .. asmCfg.lib_name .. libExt
        local libDir = util.join(ctx.prefix, "lib")
        ctx.fs.mkdirs(libDir)
        ctx.fs.write(util.join(libDir, libFile), isShared and tostring(art.formal_shared_marker) or tostring(art.formal_archive_header))
        ctx.intent.record("atomic.assemble", "lib/" .. libFile, { atoms = #atomSpecs, shared = isShared }, "ok")
        local langs = tostring(asmCfg.languages or macros.languages or "C")
        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = util.deepcopy((hdrDep and hdrDep.includes) or {}),
            libdirs = { util.join(ctx.final_prefix, "lib") },
            libs = { asmCfg.lib_name },
            abi_requirements = M.formal_abi_for(ctx, macros, langs:find("CXX", 1, true) ~= nil),
        }
    end

    -- Shared atomic family helper: build atomic CLI executable linking atomic library deps.
    function M.build_cli(ctx, macros, cfgKey)
        local depsCfg = macros.deps or {}
        local cliCfg = assert(macros[cfgKey or "cli"], "platform_macros.yaml missing cli config")
        local recipe = ctx.use(depsCfg.recipe)
        local cTc = ctx.use(depsCfg.c_toolchain)
        local prof = cTc.target_profile(ctx.target_facts)
        local src = recipe.acquire_source(ctx)
        local cliDir = cliCfg.cli_subdir and util.join(src, cliCfg.cli_subdir) or src
        local hdrDep = depsCfg.headers and assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers)) or nil
        local sources, linkLibs, depKeys, quoteDirs = {}, {}, {}, nil
        local incDirs = { render_private_config(ctx, macros, prof, src) }
        incDirs[#incDirs + 1] = cliDir
        if type(cliCfg.sources) == "table" and #cliCfg.sources > 0 then
            local srcIncs
            sources, srcIncs, quoteDirs = resolve_sources(ctx, macros, cliCfg.sources, src, hdrDep)
            for _, d in ipairs(srcIncs) do incDirs[#incDirs + 1] = d end
        else
            sources = M.collect_files(cliDir, { cliCfg.source_pattern or "%.c$" })
        end
        assert(#sources > 0, tostring(ctx.port_id or cliCfg.exe_name) .. ": no CLI sources found in " .. cliDir)

        if hdrDep then
            for _, hi in ipairs(hdrDep.includes or { util.join(hdrDep.prefix, "include") }) do incDirs[#incDirs + 1] = hi end
        end
        for _, sub in ipairs(cliCfg.include_subdirs or macros.include_subdirs or {}) do
            incDirs[#incDirs + 1] = (sub == "." or sub == "") and src or util.join(src, sub)
        end
        for _, ld in ipairs(active_dep_specs(ctx, macros, cliCfg.link_deps)) do
            local d = assert(ctx.dep(ld.id), "missing CLI dep " .. tostring(ld.id))
            for _, hi in ipairs(d.includes or {}) do incDirs[#incDirs + 1] = hi end
            if ld.lib then
                local lp = assert(M.find_dep_lib(d, { ld.lib }, { fs = ctx.fs }), "missing lib '" .. tostring(ld.lib) .. "' in " .. tostring(ld.id))
                linkLibs[#linkLibs + 1] = ld.whole_archive and whole_archive_flag(prof.os, lp) or lp
                add_rpath_key(depKeys, d, lp)
            end
        end
        add_indirect_libs(ctx, macros, prof, linkLibs, depKeys)
        for _, l in ipairs(system_libs(cliCfg, prof)) do linkLibs[#linkLibs + 1] = "-l" .. l end

        local famDefines = type(macros.defines) == "table" and macros.defines or {}
        local defines = util.concat(cliCfg.defines or famDefines.base, famDefines[prof.os])
        append_feature_defines(defines, ctx, cliCfg)

        local res = M.build_atomic_exe(ctx, {
            exe_name = cliCfg.exe_name,
            languages = cliCfg.languages or macros.languages or "C",
            sources = sources,
            include_dirs = util.uniq(incDirs),
            quote_dirs = quoteDirs,
            defines = defines,
            cflags = cliCfg.cflags or {},
            link_libs = linkLibs,
            dep_keys = depKeys,
        })
        local binDir = util.join(ctx.prefix, "bin")
        local finalBinDir = util.join(ctx.final_prefix or ctx.prefix, "bin")
        local exeExt = M.lookup_by_os((macros.artifacts or {}).exe_ext_by_os, prof.os)
        local mainExe = cliCfg.exe_name .. exeExt
        local binMap = { [cliCfg.exe_name] = util.join(finalBinDir, mainExe) }
        if prof.os ~= "windows" then
            for _, alias in ipairs(cliCfg.aliases or {}) do
                local dst = util.join(binDir, alias)
                if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                    pcall(ctx.fs.symlink, mainExe, dst)
                end
                binMap[alias] = util.join(finalBinDir, alias)
            end
        end
        res.binaries = { finalBinDir }
        res.bin_map = binMap
        return res
    end

    -- Shared atomic family helper: formal_install for atomic CLI executable (source mode).
    function M.formal_cli(ctx, macros, cfgKey)
        local depsCfg = macros.deps or {}
        local cliCfg = assert(macros[cfgKey or "cli"], "platform_macros.yaml missing cli config")
        local art = macros.artifacts or {}
        local defs = macros.abi_defaults or {}
        local src = macros.source or {}
        local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
        local exeExt = M.lookup_by_os(art.exe_ext_by_os, osName)
        local mainExe = cliCfg.exe_name .. exeExt
        local binDir = util.join(ctx.prefix, "bin")
        local finalBinDir = util.join(ctx.final_prefix, "bin")
        ctx.fs.mkdirs(binDir)
        ctx.use(depsCfg.recipe)
        ctx.use(depsCfg.c_toolchain)
        ctx.use(depsCfg.cc)
        if depsCfg.http_tar then ctx.use(depsCfg.http_tar) end
        if depsCfg.headers then
            assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers))
        end
        for _, ld in ipairs(active_dep_specs(ctx, macros, cliCfg.link_deps)) do
            assert(ctx.dep(ld.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(ld.id))
        end
        if src.url then
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
        end
        ctx.fs.write(util.join(binDir, mainExe), tostring(art.formal_exe_marker or ""))
        local binMap = { [cliCfg.exe_name] = util.join(finalBinDir, mainExe) }
        for _, alias in ipairs(cliCfg.aliases or {}) do
            local aExe = alias .. exeExt
            ctx.fs.write(util.join(binDir, aExe), tostring(art.formal_exe_marker or ""))
            binMap[alias] = util.join(finalBinDir, aExe)
        end
        ctx.intent.record("atomic.link_exe", "bin/" .. mainExe, { version = ctx.version or macros.version }, "ok")
        local langs = tostring(cliCfg.languages or macros.languages or "C")
        return {
            scope = "store",
            portable = true,
            binaries = { finalBinDir },
            bin_map = binMap,
            exports_link_artifacts = false,
            abi_requirements = M.formal_abi_for(ctx, macros, langs:find("CXX", 1, true) ~= nil),
        }
    end

    -- Shared atomic family helper: zero-recompile meta umbrella (build + formal_install).
    function M.build_meta(ctx, macros, opts)
        opts = opts or {}
        local depsCfg = macros.deps or {}
        local umb = macros.umbrella or {}
        local cmDir = nil
        if umb.cmake_package and umb.cmake_config_file then
            cmDir = util.join(ctx.prefix, "lib", "cmake", umb.cmake_package)
            ctx.fs.mkdirs(cmDir)
            local lines = {
                "# Generated zero-recompile meta umbrella for " .. tostring(macros.family),
                "get_property(_gcpkg_meta GLOBAL PROPERTY " .. tostring(umb.guard_prop) .. ")",
                'if(DEFINED _gcpkg_meta AND NOT "${_gcpkg_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
                '  message(FATAL_ERROR "gcpkg: conflicting meta slot keys")',
                "endif()",
                'set_property(GLOBAL PROPERTY ' .. tostring(umb.guard_prop) .. ' "' .. tostring(ctx.key or "") .. '")',
            }
            for _, e in ipairs(umb.members or {}) do
                local d = ctx.dep(e.id)
                if d and d.key then
                    lines[#lines + 1] = string.format(
                        'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                        e.pkg, d.key, e.pkg
                    )
                end
            end
            ctx.fs.write(util.join(cmDir, umb.cmake_config_file), table.concat(lines, "\n") .. "\n")
        end
        local primaryLibId = opts.primary_lib or depsCfg.primary_lib
        local lib = primaryLibId and ctx.dep(primaryLibId) or nil
        local hdr = depsCfg.headers and ctx.dep(depsCfg.headers) or nil
        local cli = depsCfg.cli and ctx.dep(depsCfg.cli) or nil
        local incs, libdirs, libs, bins, pcDirs, binMap = {}, {}, {}, {}, {}, {}
        local function merge_lib(d)
            if not d then return end
            for _, v in ipairs(d.includes or {}) do incs[#incs + 1] = v end
            for _, v in ipairs(d.libdirs or {}) do libdirs[#libdirs + 1] = v end
            for _, v in ipairs(d.libs or {}) do libs[#libs + 1] = v end
            for _, v in ipairs(d.pkgconfig_dirs or {}) do pcDirs[#pcDirs + 1] = v end
        end
        local function merge_cli(d)
            if not d then return end
            for _, v in ipairs(d.binaries or {}) do bins[#bins + 1] = v end
            for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
        end
        merge_lib(lib)
        for _, lid in ipairs(depsCfg.lib_list or {}) do merge_lib(ctx.dep(lid)) end
        if hdr then for _, d in ipairs(hdr.includes or {}) do incs[#incs + 1] = d end end
        merge_cli(cli)
        for _, cid in ipairs(depsCfg.cli_list or {}) do merge_cli(ctx.dep(cid)) end
        return {
            scope = "store",
            portable = true,
            meta = true,
            includes = util.uniq(incs),
            libdirs = util.uniq(libdirs),
            libs = util.uniq(libs),
            linkage = lib and lib.linkage or nil,
            binaries = util.uniq(bins),
            bin_map = binMap,
            cmake_dirs = cmDir and { cmDir } or {},
            pkgconfig_dirs = util.uniq(pcDirs),
        }
    end

    function M.formal_meta(ctx, macros, opts)
        opts = opts or {}
        local depsCfg = macros.deps or {}
        local umb = macros.umbrella or {}
        local cmDir = nil
        if umb.cmake_package and umb.cmake_config_file then
            cmDir = util.join(ctx.prefix, "lib", "cmake", umb.cmake_package)
            ctx.fs.mkdirs(cmDir)
            ctx.fs.write(util.join(cmDir, umb.cmake_config_file), "# formal meta umbrella for " .. tostring(macros.family) .. "\n")
        else
            -- tool-only families have no CMake package: leave a marker, an artifact must not be empty
            local marker = util.join(ctx.prefix, "share", "gcpkg", "meta.txt")
            ctx.fs.mkdirs(util.dirname(marker))
            ctx.fs.write(marker, tostring(macros.family) .. "\n")
        end
        local primaryLibId = opts.primary_lib or depsCfg.primary_lib
        local lib = primaryLibId and ctx.dep(primaryLibId) or nil
        local hdr = depsCfg.headers and ctx.dep(depsCfg.headers) or nil
        local cli = depsCfg.cli and ctx.dep(depsCfg.cli) or nil
        local incs, libdirs, libs, bins, binMap = {}, {}, {}, {}, {}
        local function merge_lib(d)
            if not d then return end
            for _, v in ipairs(d.includes or {}) do incs[#incs + 1] = v end
            for _, v in ipairs(d.libdirs or {}) do libdirs[#libdirs + 1] = v end
            for _, v in ipairs(d.libs or {}) do libs[#libs + 1] = v end
        end
        local function merge_cli(d)
            if not d then return end
            for _, v in ipairs(d.binaries or {}) do bins[#bins + 1] = v end
            for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
        end
        if hdr then for _, v in ipairs(hdr.includes or {}) do incs[#incs + 1] = v end end
        merge_lib(lib)
        for _, lid in ipairs(depsCfg.lib_list or {}) do merge_lib(ctx.dep(lid)) end
        merge_cli(cli)
        for _, cid in ipairs(depsCfg.cli_list or {}) do merge_cli(ctx.dep(cid)) end
        ctx.intent.record("meta.forward", tostring(primaryLibId or depsCfg.cli or macros.family), {
            has_lib = (lib ~= nil) or (#(depsCfg.lib_list or {}) > 0),
            has_hdr = (hdr ~= nil),
            has_cli = (cli ~= nil) or (#(depsCfg.cli_list or {}) > 0),
        }, "ok")
        return {
            scope = "store",
            portable = true,
            meta = true,
            includes = util.uniq(incs),
            libdirs = util.uniq(libdirs),
            libs = util.uniq(libs),
            binaries = util.uniq(bins),
            bin_map = binMap,
            cmake_dirs = cmDir and { util.join(ctx.final_prefix or ctx.prefix, "lib", "cmake", umb.cmake_package) } or {},
        }
    end

    -- Shared atomic family helper: official upstream binary-archive component (build + formal_install).
    function M.build_binary(ctx, macros, cfgKey)
        local depsCfg = macros.deps or {}
        local binCfg = assert(macros[cfgKey], "platform_macros.yaml missing binary section '" .. tostring(cfgKey) .. "'")
        local recipe = ctx.use(depsCfg.recipe)
        local ver = tostring(ctx.version or binCfg.version or macros.version)
        M.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
        local src = recipe.acquire_source(ctx)
        local dirs = binCfg.copy_dirs or { "bin", "include", "lib", "lib64", "share" }
        for _, sub in ipairs(dirs) do
            local sp = util.join(src, sub)
            local dp = util.join(ctx.prefix, sub == "lib64" and "lib" or sub)
            if ctx.fs.isdir(sp) then
                ctx.fs.mkdirs(dp)
                if type(ctx.fs.copy_tree) == "function" then
                    ctx.fs.copy_tree(sp, dp)
                else
                    for _, fn in ipairs(ctx.fs.listdir(sp) or {}) do
                        local fp = util.join(sp, fn)
                        if ctx.fs.isfile(fp) then ctx.fs.copy(fp, util.join(dp, fn)) end
                    end
                end
            end
        end
        local art = macros.artifacts or {}
        local defs = macros.abi_defaults or {}
        local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
        local exeExt = M.lookup_by_os(art.exe_ext_by_os, osName)
        local finalPrefix = ctx.final_prefix or ctx.prefix
        local bins, binMap = {}, {}
        if #(binCfg.binaries or {}) > 0 then
            local finalBin = util.join(finalPrefix, "bin")
            bins[1] = finalBin
            for _, bName in ipairs(binCfg.binaries) do
                binMap[bName] = util.join(finalBin, tostring(bName) .. exeExt)
            end
        end
        local incs = (binCfg.has_headers or ctx.fs.isdir(util.join(ctx.prefix, "include")))
            and { util.join(finalPrefix, "include") } or {}
        local libs = util.deepcopy(binCfg.libs or {})
        local libdirs = (#libs > 0 or ctx.fs.isdir(util.join(ctx.prefix, "lib")))
            and { util.join(finalPrefix, "lib") } or {}
        return {
            scope = "store",
            portable = true,
            actual_version = ver,
            binaries = bins,
            bin_map = binMap,
            includes = incs,
            libdirs = libdirs,
            libs = libs,
            exports_link_artifacts = (#libs > 0 or #incs > 0),
        }
    end

    function M.formal_binary(ctx, macros, cfgKey)
        local depsCfg = macros.deps or {}
        local binCfg = assert(macros[cfgKey], "platform_macros.yaml missing binary section '" .. tostring(cfgKey) .. "'")
        local art = macros.artifacts or {}
        local defs = macros.abi_defaults or {}
        local src = binCfg.source or (ctx.mode_def and ctx.mode_def.source) or macros.source or {}
        ctx.use(depsCfg.recipe)
        if depsCfg.http_tar then ctx.use(depsCfg.http_tar) end
        if src.url then
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
        end
        local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
        local exeExt = M.lookup_by_os(art.exe_ext_by_os, osName)
        local finalPrefix = ctx.final_prefix or ctx.prefix
        local bins, binMap = {}, {}
        if #(binCfg.binaries or {}) > 0 then
            local binDir, finalBin = util.join(ctx.prefix, "bin"), util.join(finalPrefix, "bin")
            ctx.fs.mkdirs(binDir)
            bins[1] = finalBin
            for _, bName in ipairs(binCfg.binaries) do
                local exe = tostring(bName) .. exeExt
                ctx.fs.write(util.join(binDir, exe), tostring(art.formal_exe_marker or "FORMAL_BIN"))
                binMap[bName] = util.join(finalBin, exe)
            end
        end
        local incs = {}
        if binCfg.has_headers then
            local incDir = util.join(ctx.prefix, "include")
            ctx.fs.mkdirs(incDir)
            if binCfg.marker_header then
                local dst = util.join(incDir, binCfg.marker_header)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.write(dst, "/* formal binary header */\n")
            end
            incs[1] = util.join(finalPrefix, "include")
        end
        local libs = util.deepcopy(binCfg.libs or {})
        local libdirs = {}
        if #libs > 0 then
            local libDir = util.join(ctx.prefix, "lib")
            ctx.fs.mkdirs(libDir)
            libdirs[1] = util.join(finalPrefix, "lib")
            local pfx = M.lookup_by_os(art.static_lib_prefix_by_os, osName)
            local ext = M.lookup_by_os(art.shared_lib_ext_by_os, osName)
            for _, ln in ipairs(libs) do
                ctx.fs.write(util.join(libDir, pfx .. tostring(ln) .. ext), tostring(art.formal_shared_marker or "FORMAL_LIB"))
            end
        end
        local ver = tostring(ctx.version or binCfg.version or macros.version)
        ctx.intent.record("binary.extract", tostring(cfgKey), { version = ver, sha256 = src.sha256 }, "ok")
        return {
            scope = "store",
            portable = true,
            actual_version = ver,
            binaries = bins,
            bin_map = binMap,
            includes = incs,
            libdirs = libdirs,
            libs = libs,
            exports_link_artifacts = (#libs > 0 or #incs > 0),
            abi_requirements = M.formal_abi_for(ctx, macros, false),
        }
    end

    -- Shared atomic family helper: interpreted/script module or script CLI atom (Perl/Python/M4/Shell).
    function M.build_script_atom(ctx, macros, atomName, spec)
        local depsCfg = macros.deps or {}
        local recipe = ctx.use(depsCfg.recipe)
        local ver = tostring(ctx.version or macros.version)
        M.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
        local src = recipe.acquire_source(ctx)
        local shareRoot = util.join(ctx.prefix, "share", tostring(spec.install_subdir or macros.family_slug or atomName))
        ctx.fs.mkdirs(shareRoot)
        for _, rel in ipairs(spec.sources or {}) do
            local sp = util.join(src, rel)
            assert(ctx.fs.isfile(sp), tostring(ctx.port_id or atomName) .. ": missing script source " .. sp)
            local dp = util.join(shareRoot, rel)
            ctx.fs.mkdirs(util.dirname(dp))
            ctx.fs.copy(sp, dp)
        end
        local finalPrefix = ctx.final_prefix or ctx.prefix
        local bins, binMap = {}, {}
        if #(spec.binaries or {}) > 0 then
            local binDir, finalBin = util.join(ctx.prefix, "bin"), util.join(finalPrefix, "bin")
            ctx.fs.mkdirs(binDir)
            bins[1] = finalBin
            for _, bName in ipairs(spec.binaries) do
                local ep = util.join(binDir, bName)
                local entry = spec.entry_script and util.join(finalPrefix, "share", tostring(spec.install_subdir or macros.family_slug or atomName), spec.entry_script) or ""
                ctx.fs.write(ep, "#!/usr/bin/env sh\nexec " .. tostring(spec.interpreter or "sh") .. " '" .. entry .. "' \"$@\"\n")
                binMap[bName] = util.join(finalBin, bName)
            end
        end
        return {
            scope = "store",
            portable = true,
            binaries = bins,
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end

    function M.formal_script_atom(ctx, macros, atomName, spec)
        local depsCfg = macros.deps or {}
        local src = macros.source or {}
        local art = macros.artifacts or {}
        local defs = macros.abi_defaults or {}
        ctx.use(depsCfg.recipe)
        if depsCfg.http_tar then ctx.use(depsCfg.http_tar) end
        for _, depSpec in ipairs(spec.atom_deps or {}) do
            assert(ctx.dep(depSpec.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depSpec.id))
        end
        if src.url then
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
        end
        local shareRoot = util.join(ctx.prefix, "share", tostring(spec.install_subdir or macros.family_slug or atomName))
        ctx.fs.mkdirs(shareRoot)
        for _, rel in ipairs(spec.sources or {}) do
            local dp = util.join(shareRoot, rel)
            ctx.fs.mkdirs(util.dirname(dp))
            ctx.fs.write(dp, "# formal script atom: " .. tostring(atomName) .. "\n")
        end
        local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
        local exeExt = M.lookup_by_os(art.exe_ext_by_os, osName)
        local finalPrefix = ctx.final_prefix or ctx.prefix
        local bins, binMap = {}, {}
        if #(spec.binaries or {}) > 0 then
            local binDir, finalBin = util.join(ctx.prefix, "bin"), util.join(finalPrefix, "bin")
            ctx.fs.mkdirs(binDir)
            bins[1] = finalBin
            for _, bName in ipairs(spec.binaries) do
                local exe = tostring(bName) .. exeExt
                ctx.fs.write(util.join(binDir, exe), tostring(art.formal_exe_marker or "FORMAL_SCRIPT"))
                binMap[bName] = util.join(finalBin, exe)
            end
        end
        ctx.intent.record("script.install", tostring(atomName), { sources = spec.sources or {} }, "ok")
        return {
            scope = "store",
            portable = true,
            binaries = bins,
            bin_map = binMap,
            exports_link_artifacts = false,
        }
    end

    -- Shared helper: check declared version_range against requested/default version.
    local function check_declared_version(ctx, macros)
        local ver = tostring((ctx and ctx.version) or (macros and macros.version) or "")
        local rng = (macros and macros.version_range) or (ctx and ctx.doc and ctx.doc.version_range)
        if ver ~= "" and rng and not versionMod.satisfies(ver, rng) then
            error("E_VERSION_OUT_OF_RANGE: " .. tostring((ctx and (ctx.port_id or ctx.name)) or "port")
                  .. " version " .. ver .. " outside " .. tostring(rng))
        end
        return ver
    end

    -- Shared helper: stage virtual host binaries/libs inside ctx.prefix during formal simulation.
    local function stage_formal_host_artifacts(ctx, macros, roleSpec, hostOrigin, overrideLibs, overrideBins)
        local art = (macros and macros.artifacts) or {}
        local defs = (macros and macros.abi_defaults) or {}
        local osName = (ctx and ctx.target_facts and ctx.target_facts.os) or defs.default_os or "linux"
        local exeExt = M.lookup_by_os(art.exe_ext_by_os, osName)
        local bins, binMap = {}, {}
        local binList = overrideBins or (roleSpec and roleSpec.binaries) or art.binaries or {}
        if #binList > 0 then
            local binDir, finalBin = util.join(ctx.prefix, "bin"), util.join(ctx.final_prefix, "bin")
            ctx.fs.mkdirs(binDir)
            bins[1] = finalBin
            for _, bName in ipairs(binList) do
                local exe = tostring(bName) .. exeExt
                ctx.fs.write(util.join(binDir, exe), "#!/bin/sh\nexec '" .. util.join(hostOrigin, exe) .. "' \"$@\"\n")
                binMap[bName] = util.join(finalBin, exe)
            end
        end
        local libs = overrideLibs or (roleSpec and roleSpec.libs) or art.libs or {}
        local incs, libdirs = {}, {}
        local isHeaderOnly = (roleSpec and roleSpec.header_only) or art.header_only
        if #libs > 0 or isHeaderOnly then
            local incDir, libDir = util.join(ctx.prefix, "include"), util.join(ctx.prefix, "lib")
            ctx.fs.mkdirs(incDir)
            incs[1] = util.join(ctx.final_prefix, "include")
            if #libs > 0 then
                ctx.fs.mkdirs(libDir)
                libdirs[1] = util.join(ctx.final_prefix, "lib")
                local pfx = M.lookup_by_os(art.static_lib_prefix_by_os, osName)
                if pfx == "" and osName ~= "windows" then pfx = "lib" end
                local ext = M.lookup_by_os(art.shared_lib_ext_by_os, osName)
                if ext == "" then
                    ext = (osName == "windows") and ".lib" or ((osName == "macos") and ".dylib" or ".so")
                end
                for _, ln in ipairs(libs) do
                    ctx.fs.write(util.join(libDir, pfx .. tostring(ln) .. ext), tostring(art.formal_lib_marker or art.formal_shared_marker or "FORMAL_LIB"))
                end
            end
        end
        return bins, binMap, incs, libdirs, libs
    end

    -- Shared channel-mode dispatcher for atomic assembled/CLI ports and multi-mode ports.
    function M.dispatch_channel_build(ctx, macros)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
        if mode == "external" and not (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider) then
            return ctx.use((macros.deps or {}).external_channel).bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
        end
        if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            local installFn = ch.install or ch.install_pkg
            return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(mode) .. "' has no declared channel.provider")
    end

    function M.dispatch_channel_formal(ctx, macros, libName, binList)
        local mode = ctx.mode or "source"
        local chProv = ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider
        if chProv then
            ctx.use(chProv)
        elseif mode == "external" and macros and macros.deps and macros.deps.external_channel then
            ctx.use(macros.deps.external_channel)
        end
        if ctx.faults and ctx.faults.host_pkg_drifted then
            error("E_SYSTEM_PACKAGE_DRIFT: virtual host " .. tostring(macros and macros.family) .. " drifted/missing")
        end
        if ctx.mode_def and ctx.mode_def.mutates_host and ctx.target_facts and ctx.target_facts.allow_host_install == false then
            error("E_HOST_MUTATION_FORBIDDEN: installing " .. tostring(macros and macros.family) .. " via " .. mode .. " requires --allow-host-install")
        end
        local origin = tostring((macros and macros.external and macros.external.virtual_host_bin_dir) or "/__gcpkg_sim__/bin")
        local bins, binMap = stage_formal_host_artifacts(ctx, macros, nil, origin, libName and { libName } or {}, binList or {})
        ctx.intent.record(mode == "external" and "external.bind" or "channel.install", mode .. ":" .. tostring(libName or (macros and macros.family)), { mode = mode }, "ok")
        return {
            scope = "system",
            portable = false,
            actual_version = ctx.version or (macros and macros.version),
            libs = libName and { libName } or {},
            binaries = bins,
            bin_map = binMap,
        }
    end

    -- Shared multi-mode port build & formal_install dispatcher (eliminates duplicated Lua across multi-mode ports).
    function M.multimode_build(ctx, macros, roleKey)
        check_declared_version(ctx, macros)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
        if mode == "source" then
            local roleSpec = (roleKey and macros.roles and macros.roles[roleKey]) or macros
            if roleSpec.header_only or (macros.artifacts and macros.artifacts.header_only) then
                return M.build_headers(ctx, macros)
            end
            if macros.cli then
                return M.build_cli(ctx, macros, "cli")
            end
            error("E_MODE_UNSUPPORTED: source mode requires explicit recipe for " .. tostring(ctx.port_id))
        end
        return M.dispatch_channel_build(ctx, macros)
    end

    function M.multimode_formal(ctx, macros, roleKey)
        local ver = check_declared_version(ctx, macros)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
        local roleSpec = (roleKey and macros.roles and macros.roles[roleKey]) or nil
        if mode == "source" then
            if (roleSpec and roleSpec.header_only) or (macros.artifacts and macros.artifacts.header_only) then
                return M.formal_headers(ctx, macros)
            end
            return M.formal_cli(ctx, macros, "cli")
        end
        local origin = tostring((macros.external or {}).virtual_host_bin_dir or "/__gcpkg_sim__/host/bin")
        if mode == "external" and not (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider) then
            ctx.use((macros.deps or {}).external_channel)
            if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external provider for " .. tostring(ctx.port_id))
            end
            local bins, binMap, incs, libdirs, libs = stage_formal_host_artifacts(ctx, macros, roleSpec, origin)
            ctx.intent.record("external.bind", origin, { port = ctx.port_id, version = ver }, "ok")
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                external_origin = origin,
                binaries = bins,
                bin_map = binMap,
                includes = incs,
                libdirs = libdirs,
                libs = libs,
                exports_link_artifacts = (#libs > 0 or #incs > 0),
            }
        end
        if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
            ctx.use(ctx.mode_def.channel.provider)
            local pkgName = ctx.mode_def.channel.package or tostring(ctx.port_id)
            if ctx.faults and ctx.faults.host_pkg_drifted then
                error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
            end
            if ctx.mode_def.mutates_host and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' requires --allow-host-install")
            end
            local bins, binMap, incs, libdirs, libs = stage_formal_host_artifacts(ctx, macros, roleSpec, origin)
            ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), { package = pkgName, version = ver }, "ok")
            return {
                scope = "system",
                portable = false,
                actual_version = ver,
                external_origin = origin,
                binaries = bins,
                bin_map = binMap,
                includes = incs,
                libdirs = libdirs,
                libs = libs,
                exports_link_artifacts = (#libs > 0 or #incs > 0),
            }
        end
        error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
    end


    -- =====================================================================
    -- Component family pipeline (facts.yaml-driven component families).
    -- Audit gate 172 delegation target: family `_common.lua` stays a thin
    -- behavior-only factory; all static truth lives in facts.yaml /
    -- platform_macros.yaml. kind lib -> build_atomic_lib (real compile),
    -- kind tool -> build_atomic_exe, kind data -> source-payload staging.
    -- =====================================================================
    local function family_dir_for(ctx)
        local pdir = ctx.port_dir or "."
        if ctx.fs and ctx.fs.isfile(util.join(pdir, "facts.yaml")) then return pdir end
        if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "facts.yaml")) then
            return ctx.family_dir
        end
        return util.dirname(pdir)
    end

    local function load_yaml(ctx, rel)
        local p = util.join(family_dir_for(ctx), rel)
        local txt = ctx.fs and ctx.fs.read(p) or nil
        if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(p)) end
        return yaml.parse(txt) or {}
    end

    local function load_facts(ctx) return load_yaml(ctx, "facts.yaml") end

    local function atomic_of(ctx, macros)
        return ctx.use((macros.deps or {}).recipe).atomic
    end

    local function check_version_range(ctx, facts)
        local ver = tostring(ctx.version or facts.version or "")
        local rng = facts.version_range or (ctx.doc and ctx.doc.version_range)
        if ver ~= "" and rng and not versionMod.satisfies(ver, rng) then
            error("E_VERSION_OUT_OF_RANGE: " .. tostring(ctx.port_id) .. " version " .. ver .. " outside " .. tostring(rng))
        end
        return ver
    end

    local function exe_ext(ctx, facts, macros)
        local osName = (ctx.target_facts and ctx.target_facts.os)
            or ((macros.abi_defaults or {}).default_os)
        local m = (facts.artifacts and facts.artifacts.exe_ext_by_os) or {}
        return m[osName] or m.default or ""
    end

    local function comp_name(ctx)
        return assert(tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$"), "E_PORT_INVALID: cannot derive GCC component")
    end

    local function stage_bins(ctx, facts, macros, binList, hostOrigin)
        local ext = exe_ext(ctx, facts, macros)
        local binDir = util.join(ctx.prefix, "bin")
        local finalBin = util.join(ctx.final_prefix, "bin")
        local binMap, exportedBins = {}, {}
        if #(binList or {}) > 0 then
            ctx.fs.mkdirs(binDir)
            exportedBins[1] = finalBin
            for _, b in ipairs(binList) do
                local fn = b .. ext
                local body = hostOrigin and ("#!/bin/sh\nexec '" .. util.join(hostOrigin, fn) .. "' \"$@\"\n")
                    or tostring(facts.artifacts.formal_exe_marker)
                ctx.fs.write(util.join(binDir, fn), body)
                binMap[b] = util.join(finalBin, fn)
            end
        end
        return exportedBins, binMap
    end

    local function stage_libs(ctx, facts, cspec)
        local incs, libdirs = {}, {}
        for _, rel in ipairs(cspec.include_subdirs or {}) do
            ctx.fs.mkdirs(util.join(ctx.prefix, rel))
            incs[#incs + 1] = util.join(ctx.final_prefix, rel)
        end
        for _, rel in ipairs(cspec.lib_subdirs or {}) do
            ctx.fs.mkdirs(util.join(ctx.prefix, rel))
            libdirs[#libdirs + 1] = util.join(ctx.final_prefix, rel)
        end
        for _, rel in ipairs(cspec.virtual_files or {}) do
            local p = util.join(ctx.prefix, rel)
            if not ctx.fs.isfile(p) then
                ctx.fs.mkdirs(util.dirname(p))
                ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
            end
        end
        return incs, libdirs
    end

    local function strip_and_guard_vendored(ctx, srcDir, srcs, excludeList, ownedPaths)
        if #(excludeList or {}) == 0 then return srcs end
        for _, ex in ipairs(excludeList) do
            local exPath = util.join(srcDir, ex)
            if ctx.fs.isdir(exPath) or ctx.fs.isfile(exPath) then
                ctx.fs.rm(exPath)
            end
        end
        -- Ownership guard: a component may never CLAIM (extract_paths) code that lives in an
        -- excluded third-party tree (ATOMIC Sec 2.1). Broad directory extracts may drag excluded
        -- subtrees in; those are discarded below, not an error.
        for _, o in ipairs(ownedPaths or {}) do
            local norm = tostring(o):gsub("\\", "/")
            for _, ex in ipairs(excludeList) do
                local nex = tostring(ex):gsub("\\", "/"):gsub("/+$", "")
                if norm == nex or norm:sub(1, #nex + 1) == (nex .. "/") then
                    error("E_VENDORED_THIRD_PARTY: component claims forbidden vendored GCC tree '" .. nex .. "' in " .. tostring(ctx.port_id))
                end
            end
        end
        local out = {}
        for _, s in ipairs(srcs or {}) do
            local norm = tostring(s):gsub("\\", "/")
            local dropped = false
            for _, ex in ipairs(excludeList) do
                local nex = tostring(ex):gsub("\\", "/"):gsub("/+$", "")
                if norm:find("/" .. nex .. "/", 1, true) or norm:sub(1, #nex + 1) == (nex .. "/") then
                    dropped = true
                    break
                end
            end
            if not dropped then out[#out + 1] = s end
        end
        return out
    end

    -- Behavior glue: component TUs -- upstream sub-package manifest first (platform_macros.yaml
    -- component_build), dynamic walk as fallback.
    local function collect_tus(ctx, srcDir, cspec, macros, cname)
        local root = util.join(srcDir, cspec.subdir)
        local man = (macros.component_build or {})[cname or ""]
        if man and type(man.sources) == "table" then
            local out = {}
            for _, rel in ipairs(man.sources) do out[#out + 1] = util.join(root, rel) end
            return out
        end
        local exts = {}
        for _, e in ipairs((macros.compile or {}).source_exts or {}) do exts[#exts + 1] = e:gsub("%.", "%%.") .. "$" end
        if #exts == 0 then exts = { "%.cc$", "%.c$" } end
        local out = {}
        for _, rel in ipairs((ctx.fs.walk_files and ctx.fs.walk_files(root)) or {}) do
            for _, pat in ipairs(exts) do
                if rel:match(pat) then out[#out + 1] = util.join(root, rel); break end
            end
        end
        return out
    end

    -- Behavior glue: component-level compile face. Explicit facts.components.*.defines
    -- win; otherwise a kind lib carries the base define set and a tool stays clean.
    local function build_defines(cspec, macros, isLib)
        if type(cspec.defines) == "table" then
            local out = {}
            for _, d in ipairs(cspec.defines) do out[#out + 1] = d end
            return out
        end
        local out = {}
        if isLib then
            for _, d in ipairs((macros.defines or {}).base or {}) do out[#out + 1] = d end
            if (cspec.compile_role or "") == "generator" then
                for _, d in ipairs((macros.defines or {}).generator or {}) do out[#out + 1] = d end
            end
        end
        return out
    end

    local function build_cflags(macros, osName, cspec)
        local out = {}
        if osName ~= "windows" then
            for _, f in ipairs((macros.cflags or {}).posix or {}) do out[#out + 1] = f end
            -- per-component cflags face (facts.components.<name>.cflags): when present it
            -- REPLACES the family-wide language_std default (a library built as a whole set
            -- of -std=gnu++98/11/17/20/23/26 units cannot carry one global std), and appends
            -- any extra per-component flags (e.g. -fno-rtti -fno-exceptions for libsupc++).
            local cspecFlags = cspec and cspec.cflags
            if type(cspecFlags) == "table" and #cspecFlags > 0 then
                for _, f in ipairs(cspecFlags) do out[#out + 1] = f end
            else
                local std = (macros.language_std or {}).cxx
                if std then out[#out + 1] = std end
            end
        else
            for _, f in ipairs((macros.cflags or {}).windows or {}) do out[#out + 1] = f end
        end
        return out
    end

    -- Behavior glue: component-level include face. cspec.include_subdirs (paths
    -- relative to the source root) wins; default stays the classic {include}.
    local function cspec_incdirs(srcDir, cspec, privDir)
        local dirs = { privDir, util.join(srcDir, cspec.subdir) }
        local subs = cspec.include_subdirs
        if subs == nil then subs = { "include" } end
        for _, sub in ipairs(subs) do dirs[#dirs + 1] = util.join(srcDir, sub) end
        return dirs
    end

    -- Behavior glue: render the configure-substitute host config (data: platform_macros.yaml
    -- rendered_headers) plus a version-derived bversion.h into a private include dir.
    local function render_private_headers(ctx, macros, facts, privDir)
        ctx.fs.mkdirs(privDir)
        local rh = macros.rendered_headers or {}
        local cfg = rh.config_h
        if cfg then
            local lines = { "#ifndef " .. tostring(cfg.guard), "#define " .. tostring(cfg.guard) }
            for name, val in pairs(cfg.defines or {}) do
                lines[#lines + 1] = "#define " .. tostring(name) .. " " .. tostring(val)
            end
            for _, hdr in ipairs(rh.config_h_includes or {}) do
                lines[#lines + 1] = "#include <" .. tostring(hdr) .. ">"
            end
            lines[#lines + 1] = "#endif"
            local body = table.concat(lines, "\n") .. "\n"
            for _, alias in ipairs(rh.also_as or { "config.h" }) do
                ctx.fs.write(util.join(privDir, alias), body)
            end
        end
        local maj, min = tostring(facts.version or ""):match("^(%d+)%.(%d+)")
        if maj then
            ctx.fs.write(util.join(privDir, "bversion.h"),
                "#define BUILDING_GCC_MAJOR " .. maj .. "\n#define BUILDING_GCC_MINOR " .. min .. "\n")
        end
        return privDir
    end

    local function aggregate_subports(ctx, facts, isFormal)
        local umb = (facts.artifacts and facts.artifacts.umbrella_subports) or {}
        local bins, binMap, incs, libdirs, rdirs = {}, {}, {}, {}, {}
        local function merge_dep(depId, required)
            local d = ctx.dep(depId)
            if not d then
                if required then error("E_UNDECLARED_PLUGIN_DEPENDENCY: GCC source umbrella requires " .. tostring(depId)) end
                return
            end
            for _, b in ipairs(d.binaries or {}) do bins[#bins + 1] = b end
            for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
            for _, i in ipairs(d.includes or {}) do incs[#incs + 1] = i end
            for _, l in ipairs(d.libdirs or {}) do libdirs[#libdirs + 1] = l end
            for _, r in ipairs(d.runtime_libdirs or {}) do rdirs[#rdirs + 1] = r end
        end
        for _, depId in ipairs(umb.core or {}) do merge_dep(depId, true) end
        for _, depId in ipairs(umb.optional or {}) do merge_dep(depId, false) end
        if isFormal then
            for _, rel in ipairs(facts.artifacts.external_runtime_files or {}) do
                local p = util.join(ctx.prefix, rel)
                ctx.fs.mkdirs(util.dirname(p))
                ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
            end
            libdirs[#libdirs + 1] = util.join(ctx.final_prefix, "lib")
            rdirs[#rdirs + 1] = util.join(ctx.final_prefix, "lib")
        else
            for _, rel in ipairs(facts.artifacts.external_runtime_files or {}) do
                local bn = util.basename(rel)
                for _, srcDir in ipairs(rdirs) do
                    local cand = util.join(srcDir, bn)
                    if ctx.fs.isfile(cand) then
                        local dst = util.join(ctx.prefix, rel)
                        ctx.fs.mkdirs(util.dirname(dst))
                        ctx.fs.copy(cand, dst)
                        libdirs[#libdirs + 1] = util.join(ctx.final_prefix or ctx.prefix, "lib")
                        rdirs[#rdirs + 1] = util.join(ctx.final_prefix or ctx.prefix, "lib")
                        break
                    end
                end
            end
        end
        return util.uniq(bins), binMap, util.uniq(incs), util.uniq(libdirs), util.uniq(rdirs)
    end

    local function stage_host_runtime_files(ctx, facts)
        for _, rel in ipairs(facts.artifacts.external_runtime_files or {}) do
            local p = util.join(ctx.prefix, rel)
            ctx.fs.mkdirs(util.dirname(p))
            ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
        end
        return { util.join(ctx.final_prefix, "lib") }
    end

    function M.component_inputs(ctx)
        local facts = load_facts(ctx)
        local src = facts.source or {}
        return {
            version = check_version_range(ctx, facts),
            component = comp_name(ctx),
            url = src.url,
            sha256 = src.sha256,
        }
    end

    function M.build_component(ctx)
        local facts = load_facts(ctx)
        local macros = load_yaml(ctx, "platform_macros.yaml")
        check_version_range(ctx, facts)
        local cname = comp_name(ctx)
        local cspec = assert(facts.components and facts.components[cname], "missing GCC component " .. cname)
        local cc = ctx.use(facts.deps.cc_bootstrap)
        local ht = ctx.use(facts.deps.http_tar)
        local src = facts.source or {}
        local extractList = {}
        for _, rel in ipairs((macros.acquire or {}).shared_extract_paths or {}) do extractList[#extractList + 1] = rel end
        for _, rel in ipairs(cspec.extract_paths or {}) do extractList[#extractList + 1] = rel end
        local srcDir = ht.prepare({
            url = src.url,
            sha256 = src.sha256,
            strip = src.strip,
            extract_paths = extractList,
            exclude_paths = src.exclude_paths,
        }, ctx.src_dir, {
            scope = ctx,
            fs = ctx.fs,
            offline = ctx.offline,
            cache_dir = ctx.cache_dir,
            log = ctx.log,
        })
        local tus = collect_tus(ctx, srcDir, cspec, macros, cname)
        tus = strip_and_guard_vendored(ctx, srcDir, tus, src.exclude_paths, cspec.extract_paths)
        local atomic = atomic_of(ctx, macros)
        local osName = (ctx.target_facts and ctx.target_facts.os) or ((macros.abi_defaults or {}).default_os)
        local privDir = render_private_headers(ctx, macros, facts, util.join(ctx.build_dir, "priv_include"))
        local bins, binMap = {}, {}
        if cspec.kind == "lib-assembled" then
            -- §7.0.4 thin assembly: merge the member component archives into
            -- `virtual_files[1]` (e.g. lib/libiberty.a). The consumer contract
            -- (`libs`, `virtual_files`) stays the family's public face; each
            -- member is its own compiled atom (gate 172 pattern).
            local archives = {}
            for _, depId in ipairs(cspec.assembles or {}) do
                local d = assert(ctx.dep(depId), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing assembly member " .. tostring(depId))
                local lp = assert(M.find_dep_lib(d, d.libs or {}, { static_only = true, fs = ctx.fs }),
                    "missing member archive for " .. tostring(depId))
                archives[#archives + 1] = lp
            end
            assert(#archives > 0, "lib-assembled " .. cname .. ": empty assembles list")
            local asmBase = tostring(cspec.virtual_files[1]):match("([^/]+)%.a$") or cname
            asmBase = asmBase:gsub("^lib", "")
            atomic.assemble_library(ctx, {
                lib_name = asmBase,
                atom_archives = archives,
                shared = false,
                prefix = ctx.prefix,
                work_subdir = cname,
            })
            -- Place the assembled archive at the declared virtual_files path
            -- (e.g. a lib/libcc1.so contract over the static thin assembly).
            local vfPath = util.join(ctx.prefix, cspec.virtual_files[1])
            local produced = util.join(ctx.prefix, "lib", "lib" .. asmBase .. ".a")
            if vfPath ~= produced and ctx.fs.isfile(produced) then
                ctx.fs.mkdirs(util.dirname(vfPath))
                ctx.fs.copy(produced, vfPath)
            end
        elseif cspec.kind == "lib" and #(cspec.virtual_files or {}) > 0 and #tus > 0 then
            -- Real static archive via the atomic compile pipeline (gate 172).
            local libBase = tostring(cspec.virtual_files[1]):match("([^/]+)%.a$") or cname
            libBase = libBase:gsub("^lib", "")
            local res = atomic.build_atomic_lib(ctx, {
                lib_name = libBase,
                sources = tus,
                defines = build_defines(cspec, macros, true),
                cflags = build_cflags(macros, osName, cspec),
                include_dirs = cspec_incdirs(srcDir, cspec, privDir),
                languages = "CXX C",
                work_subdir = cname,
            })
            local vf = util.join(ctx.prefix, cspec.virtual_files[1])
            ctx.fs.mkdirs(util.dirname(vf))
            if res and res.path and ctx.fs.isfile(res.path) then
                ctx.fs.copy(res.path, vf)
            end
        elseif #(cspec.binaries or {}) > 0 then
            local ext = exe_ext(ctx, facts, macros)
            local binDir = util.join(ctx.prefix, "bin")
            local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
            ctx.fs.mkdirs(binDir)
            bins[1] = finalBin
            for _, b in ipairs(cspec.binaries) do
                local outExe = util.join(binDir, b .. ext)
                if #tus > 0 then
                    atomic.build_atomic_exe(ctx, {
                        exe_name = b,
                        sources = tus,
                        defines = build_defines(cspec, macros, false),
                        cflags = build_cflags(macros, osName, cspec),
                        include_dirs = cspec_incdirs(srcDir, cspec, privDir),
                        languages = "CXX C",
                        work_subdir = cname,
                        prefix = ctx.prefix,
                    })
                end
                binMap[b] = util.join(finalBin, b .. ext)
            end
        end
        local incs, libdirs = stage_libs(ctx, facts, cspec)
        return {
            scope = "store", portable = true,
            linkage = ((cspec.kind == "lib") or (cspec.kind == "lib-assembled")) and "shared" or nil,
            binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = libdirs,
            libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
        }
    end

    function M.formal_component(ctx)
        local facts = load_facts(ctx)
        local macros = load_yaml(ctx, "platform_macros.yaml")
        local ver = check_version_range(ctx, facts)
        local cname = comp_name(ctx)
        local cspec = assert(facts.components and facts.components[cname], "missing GCC component " .. cname)
        ctx.use(facts.deps.cc_bootstrap)
        ctx.use(facts.deps.http_tar)
        local src = facts.source or {}
        ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
        local bins, binMap = stage_bins(ctx, facts, macros, cspec.binaries, nil)
        local incs, libdirs = stage_libs(ctx, facts, cspec)
        ctx.intent.record("atomic.compile", "gcc/" .. cname, {
            component = cname,
            version = ver,
            subdir = cspec.subdir,
            sha256 = src.sha256,
            exclude_paths = src.exclude_paths or {},
            isolation_flags = facts.configure_isolation_flags or {},
        }, "ok")
        return {
            scope = "store", portable = true,
            linkage = ((cspec.kind == "lib") or (cspec.kind == "lib-assembled")) and "shared" or nil,
            binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = libdirs,
            libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
        }
    end

    function M.family_meta_inputs(ctx)
        local facts = load_facts(ctx)
        local src = facts.source or {}
        return {
            version = check_version_range(ctx, facts),
            url = src.url,
            sha256 = src.sha256,
        }
    end

    function M.build_family_meta(ctx)
        local facts = load_facts(ctx)
        check_version_range(ctx, facts)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
        if mode == "external" then
            return ctx.use(facts.deps.external_channel).bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
        end
        local chDef = facts.channels and facts.channels[mode]
        if chDef then
            return ctx.use(chDef.plugin).install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package })
        end
        if mode == "source" then
            if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
            local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts, false)
            return {
                scope = "store", portable = true, meta = true,
                binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                exports_link_artifacts = false,
            }
        end
        error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
    end

    function M.formal_family_meta(ctx)
        local facts = load_facts(ctx)
        local macros = load_yaml(ctx, "platform_macros.yaml")
        local ver = check_version_range(ctx, facts)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)

        if mode == "external" then
            ctx.use(facts.deps.external_channel)
            if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external GCC toolchain")
            end
            local bins, binMap = stage_bins(ctx, facts, macros, facts.artifacts.external_binaries, facts.external.virtual_host_bin_dir)
            local rdirs = stage_host_runtime_files(ctx, facts)
            ctx.intent.record("external.bind", facts.external.virtual_host_bin_dir, {
                port = ctx.port_id, version = ver, binaries = facts.artifacts.external_binaries,
            }, "ok")
            return {
                scope = "system", portable = false, actual_version = ver, external_origin = facts.external.virtual_host_bin_dir,
                binaries = bins, bin_map = binMap, libdirs = rdirs, runtime_libdirs = rdirs,
                exports_link_artifacts = false,
            }
        end

        local chDef = facts.channels and facts.channels[mode]
        if chDef then
            ctx.use(chDef.plugin)
            local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
            if ctx.faults and ctx.faults.host_pkg_drifted then
                error("E_SYSTEM_PACKAGE_DRIFT: virtual host GCC package '" .. tostring(pkgName) .. "' drifted")
            end
            if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
            end
            local bins, binMap = stage_bins(ctx, facts, macros, facts.artifacts.external_binaries, chDef.virtual_host_bin_dir)
            local rdirs = stage_host_runtime_files(ctx, facts)
            ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                port = ctx.port_id, package = pkgName, version = ver,
            }, "ok")
            return {
                scope = "system", portable = false, actual_version = ver, external_origin = chDef.virtual_host_bin_dir,
                binaries = bins, bin_map = binMap, libdirs = rdirs, runtime_libdirs = rdirs,
                exports_link_artifacts = false,
            }
        end

        if mode == "source" then
            if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
            local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts, true)
            local marker = util.join(ctx.prefix, facts.artifacts.meta_marker_rel)
            ctx.fs.mkdirs(util.dirname(marker))
            ctx.fs.write(marker, tostring(ctx.port_id) .. "@" .. ver)
            ctx.intent.record("meta.forward", "gcc-source-store", { version = ver, tools = #util.keys(binMap) }, "ok")
            return {
                scope = "store", portable = true, meta = true,
                binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                exports_link_artifacts = false,
            }
        end

        error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
    end


    -- =====================================================================
    -- Atoms-yaml bootstrap family pipelines (cc[bootstrap] Boundary #32/#48
    -- form: pkgconf-style families compiled strictly via plugins/systems/cc,
    -- zero CMake/Meson/Autotools/pkgconf cycle). Audit gate 172 delegation
    -- target: family _common.lua stays a thin behavior-only factory.
    -- =====================================================================
    local function boot_family_dir(ctx)
        local pdir = ctx.port_dir or "."
        if ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml")) then return pdir end
        if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml")) then return ctx.family_dir end
        return util.dirname(pdir)
    end

    local function boot_read_yaml(ctx, relPath)
        local full = util.join(boot_family_dir(ctx), relPath)
        local txt = ctx.fs and ctx.fs.read(full) or nil
        if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full)) end
        return yaml.parse(txt) or {}
    end

    local function boot_load_macros(ctx) return boot_read_yaml(ctx, "platform_macros.yaml") end

    local function boot_load_atoms(ctx, macros)
        return boot_read_yaml(ctx, assert(macros.files and macros.files.atoms, "platform_macros.yaml missing files.atoms"))
    end

    local function boot_lookup_os(tbl, osName)
        if type(tbl) ~= "table" then return "" end
        if tbl[osName] ~= nil then return tbl[osName] end
        return tbl.default or ""
    end

    local function boot_resolve_macros(ctx, macros)
        local cm = macros.config_macros or {}
        local tgt = ctx.target_facts or {}
        local defs = macros.abi_defaults or {}
        local osName = tgt.os or defs.default_os
        local libc = tgt.libc or boot_lookup_os(defs.libc_by_os, osName)
        local out = {}
        local function apply(tbl)
            if type(tbl) ~= "table" then return end
            for k, v in pairs(tbl) do out[k] = v end
        end
        apply(cm.base)
        if osName ~= "windows" then apply(cm.posix) end
        if type(cm.os) == "table" then apply(cm.os[osName]) end
        if type(cm.libc) == "table" then apply(cm.libc[libc]) end
        return out
    end

    local function boot_render_config(macroMap)
        local lines = { "/* Generated by gcpkg ports/pkgconf/config from platform_macros.yaml */", "#ifndef LIBPKGCONF_CONFIG_H", "#define LIBPKGCONF_CONFIG_H" }
        for _, k in ipairs(util.keys(macroMap)) do
            local v = macroMap[k]
            if v == false then
                lines[#lines + 1] = "/* #undef " .. k .. " */"
            elseif v ~= nil then
                lines[#lines + 1] = "#define " .. k .. " " .. tostring(v)
            end
        end
        lines[#lines + 1] = "#endif"
        return table.concat(lines, "\n") .. "\n"
    end

    local function boot_formal_abi(ctx, macros)
        local defs = macros.abi_defaults or {}
        local tgt = ctx.target_facts or {}
        local osName = tgt.os or defs.default_os
        local libc = tgt.libc or boot_lookup_os(defs.libc_by_os, osName)
        local abi = { os = osName, arch = tgt.arch or defs.default_arch, libc = libc }
        if libc == boot_lookup_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
            abi.min_glibc = defs.min_glibc
        end
        return abi
    end

    local function boot_fetch(ctx, macros, extractPaths)
        local src = macros.source or {}
        return ctx.use((macros.deps or {}).http_tar).prepare({
            url = src.url,
            sha256 = src.sha256,
            strip = src.strip,
            extract_paths = extractPaths,
        }, ctx.src_dir, { scope = ctx, fs = ctx.fs, offline = ctx.offline, cache_dir = ctx.cache_dir, log = ctx.log })
    end

    local function boot_atom_name(ctx)
        local leaf = tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$")
        if not leaf or leaf == "" then error("E_PORT_INVALID: cannot derive atom name from " .. tostring(ctx.port_id)) end
        return leaf
    end

        local function boot_resolve_atom(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local name = boot_atom_name(ctx)
            local spec = atomsDoc.atoms and atomsDoc.atoms[name]
            if type(spec) ~= "table" then error("E_PORT_MISSING_DATA_YAML: atom '" .. name .. "' missing in atoms.yaml") end
            return macros, name, spec
        end

    function M.boot_config_inputs(ctx)
            local macros = boot_load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
    end

    function M.boot_config_build(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local srcDir = boot_fetch(ctx, macros, src.config_extract_paths)
            local incRoot = util.join(ctx.prefix, "include", art.include_subdir)
            local hdrDir = util.join(ctx.prefix, "include", art.header_subdir)
            ctx.fs.mkdirs(hdrDir)
            for _, h in ipairs(art.public_headers or {}) do
                local sp = util.join(srcDir, "libpkgconf", h)
                if ctx.fs.isfile(sp) then ctx.fs.copy(sp, util.join(hdrDir, h)) end
            end
            ctx.fs.write(util.join(hdrDir, "config.h"), boot_render_config(boot_resolve_macros(ctx, macros)))
            return {
                scope = "store",
                portable = true,
                includes = { util.join(ctx.final_prefix or ctx.prefix, "include", art.include_subdir), util.join(ctx.final_prefix or ctx.prefix, "include", art.header_subdir) },
            }
    end

    function M.boot_config_formal(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.http_tar)
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local hdrDir = util.join(ctx.prefix, "include", art.header_subdir)
            ctx.fs.mkdirs(hdrDir)
            ctx.fs.write(util.join(hdrDir, "config.h"), boot_render_config(boot_resolve_macros(ctx, macros)))
            for _, h in ipairs(art.public_headers or {}) do
                ctx.fs.write(util.join(hdrDir, h), "/* formal header: " .. h .. " */\n")
            end
            ctx.intent.record("source.extract", util.join("include", art.header_subdir), {
                version = ctx.version or macros.version,
                sha256 = src.sha256,
                headers = #(art.public_headers or {}),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                includes = {
                    util.join(ctx.final_prefix, "include", art.include_subdir),
                    util.join(ctx.final_prefix, "include", art.header_subdir),
                },
            }
    end

    function M.boot_atom_inputs(ctx)
            local macros, name, spec = boot_resolve_atom(ctx)
            local src = macros.source or {}
            local digests = spec.defines and ctx.use(macros.deps.recipe).atomic.patch_digests(ctx, spec.sources) or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, atom = name, sources = spec.sources, digests = digests }
    end

    function M.boot_atom_build(ctx)
            local macros, name, spec = boot_resolve_atom(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local cfg = assert(ctx.dep(depsCfg.config), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.config))

            local extract = util.concat(spec.headers or {})
            for _, e in ipairs(spec.sources or {}) do extract[#extract + 1] = type(e) == "table" and e.src or e end
            local srcDir = boot_fetch(ctx, macros, extract)
            local fullSrcs = {}
            for _, e in ipairs(spec.sources or {}) do
                local p = util.join(srcDir, type(e) == "table" and e.src or e)
                if type(e) == "table" and e.patch then
                    -- §7.0.4: cut the shared file down to the functions this atom owns.
                    local atomic = ctx.use(depsCfg.recipe).atomic
                    local doc = atomic.read_family_yaml(ctx, e.patch)
                    p = atomic.patch_file_anchors(p, util.join(ctx.build_dir, "patched_src", e.src), doc.rules, { port = ctx.port_id, fs = ctx.fs })
                end
                fullSrcs[#fullSrcs + 1] = p
            end
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libName = tostring(art.lib_prefix) .. name:gsub("%-", "_")
            local libFile = boot_lookup_os(art.static_lib_prefix_by_os, osName) .. libName .. boot_lookup_os(art.static_lib_ext_by_os, osName)
            local outLib = util.join(ctx.prefix, "lib", libFile)
            cc.static_lib({
                sources = fullSrcs,
                includes = util.concat(cfg.includes or {}, { srcDir }),
                defines = util.concat((macros.defines and macros.defines.base) or {}, spec.defines or {}),
                std = "c99",
                pic = true,
                output = outLib,
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            })
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                includes = util.deepcopy(cfg.includes or {}),
                libdirs = { util.join(ctx.final_prefix or ctx.prefix, "lib") },
                libs = { libName },
            }
    end

    function M.boot_atom_formal(ctx)
            local macros, name, spec = boot_resolve_atom(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            ctx.use(depsCfg.cc_bootstrap)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.config) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. name .. "' requires " .. tostring(depsCfg.config))
            end
            for _, e in ipairs(spec.sources or {}) do
                if type(e) == "table" and e.patch then ctx.use(depsCfg.recipe).atomic.read_family_yaml(ctx, e.patch) end
            end
            for _, depId in ipairs(spec.deps or {}) do
                if not ctx.dep(depId) then
                    error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. name .. "' requires " .. tostring(depId))
                end
            end
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libName = tostring(art.lib_prefix) .. name:gsub("%-", "_")
            local libFile = boot_lookup_os(art.static_lib_prefix_by_os, osName) .. libName .. boot_lookup_os(art.static_lib_ext_by_os, osName)
            ctx.fs.mkdirs(util.join(ctx.prefix, "lib"))
            ctx.fs.write(util.join(ctx.prefix, "lib", libFile), tostring(art.formal_archive_header) .. "-- formal atom: " .. name .. "\n")
            ctx.intent.record("atomic.compile", "lib/" .. libFile, {
                atom = name,
                builder = depsCfg.cc_bootstrap,
                source_count = #(spec.sources or {}),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { libName },
                abi_requirements = boot_formal_abi(ctx, macros),
            }
    end

    function M.boot_lib_inputs(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            return { version = ctx.version or macros.version, atoms = atomsDoc.lib_atoms or {} }
    end

    function M.boot_lib_build(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local cfg = assert(ctx.dep(depsCfg.config), "missing config dep")
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libFile = boot_lookup_os(art.static_lib_prefix_by_os, osName) .. art.assembled_lib .. boot_lookup_os(art.static_lib_ext_by_os, osName)
            local arBin = cc and ctx.use("plugins/toolchain/c-toolchain").bintool("ar")
            local mergeDir = util.join(ctx.build_dir, "merge_objs")
            ctx.fs.mkdirs(mergeDir)
            local objs = {}
            for idx, atomId in ipairs(atomsDoc.lib_atoms or {}) do
                local d = assert(ctx.dep(atomId), "missing atom dep " .. atomId)
                local sub = util.join(mergeDir, string.format("a%02d", idx))
                ctx.fs.mkdirs(sub)
                local arc = util.join(d.libdirs[1], boot_lookup_os(art.static_lib_prefix_by_os, osName) .. d.libs[1] .. boot_lookup_os(art.static_lib_ext_by_os, osName))
                ctx.exec({ arBin, "x", arc }, { cwd = sub, env = ctx.env, log = ctx.log })
                for _, fn in ipairs(ctx.fs.listdir(sub) or {}) do
                    if fn:match("%.o$") or fn:match("%.obj$") then
                        local dst = util.join(mergeDir, string.format("a%02d_%s", idx, fn))
                        ctx.fs.rename(util.join(sub, fn), dst)
                        objs[#objs + 1] = dst
                    end
                end
            end
            local outLib = util.join(ctx.prefix, "lib", libFile)
            cc.archive({ objects = objs, output = outLib, cwd = mergeDir, exec = ctx.exec, env = ctx.env, log = ctx.log })
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                includes = util.deepcopy(cfg.includes or {}),
                libdirs = { util.join(ctx.final_prefix or ctx.prefix, "lib") },
                libs = { art.assembled_lib },
            }
    end

    function M.boot_lib_formal(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            ctx.use(depsCfg.cc_bootstrap)
            for _, atomId in ipairs(atomsDoc.lib_atoms or {}) do
                if not ctx.dep(atomId) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: lib requires " .. atomId) end
            end
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libFile = boot_lookup_os(art.static_lib_prefix_by_os, osName) .. art.assembled_lib .. boot_lookup_os(art.static_lib_ext_by_os, osName)
            ctx.fs.mkdirs(util.join(ctx.prefix, "lib"))
            ctx.fs.write(util.join(ctx.prefix, "lib", libFile), tostring(art.formal_archive_header) .. "-- formal thin assembly libpkgconf\n")
            ctx.intent.record("atomic.assemble", "lib/" .. libFile, {
                atom_count = #(atomsDoc.lib_atoms or {}),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { art.assembled_lib },
                abi_requirements = boot_formal_abi(ctx, macros),
            }
    end

    function M.boot_cli_inputs(ctx, key)
        key = key or "cli"
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, sources = atomsDoc[key].sources }
    end

    function M.boot_cli_build(ctx, key)
        key = key or "cli"
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local cfg = assert(ctx.dep(depsCfg.config), "missing config dep")
            local extract = util.concat(atomsDoc[key].sources or {}, atomsDoc[key].headers or {})
            local srcDir = boot_fetch(ctx, macros, extract)
            local fullSrcs = {}
            for _, rel in ipairs(atomsDoc[key].sources or {}) do fullSrcs[#fullSrcs + 1] = util.join(srcDir, rel) end
            local includes = util.concat(cfg.includes or {}, { srcDir })
            for _, h in ipairs(atomsDoc[key].headers or {}) do includes[#includes + 1] = util.join(srcDir, util.dirname(h)) end
            local libDirs, libs = {}, {}
            for _, depId in ipairs(atomsDoc[key].deps or {}) do
                local d = assert(ctx.dep(depId), "missing cli dep " .. depId)
                for _, ld in ipairs(d.libdirs or {}) do libDirs[#libDirs + 1] = ld end
                for _, l in ipairs(d.libs or {}) do libs[#libs + 1] = l end
            end
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local exeExt = boot_lookup_os(art.exe_ext_by_os, osName)
            local mainExe = atomsDoc[key].exe_name .. exeExt
            local outExe = util.join(ctx.prefix, "bin", mainExe)
            cc.executable({
                sources = fullSrcs,
                includes = util.uniq(includes),
                defines = (macros.defines and macros.defines.base) or {},
                libdirs = util.uniq(libDirs),
                libs = libs,
                std = "c99",
                output = outExe,
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            })
            local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
            local binMap = { [atomsDoc[key].exe_name] = util.join(finalBin, mainExe) }
            for _, aliasName in ipairs(atomsDoc[key].aliases or {}) do
                local aExe = aliasName .. exeExt
                local aPath = util.join(ctx.prefix, "bin", aExe)
                if not ctx.fs.exists(aPath) then pcall(ctx.fs.symlink, mainExe, aPath) end
                binMap[aliasName] = util.join(finalBin, aExe)
            end
            return { scope = "store", portable = true, binaries = { finalBin }, bin_map = binMap, exports_link_artifacts = false }
    end

    function M.boot_cli_formal(ctx, key)
        key = key or "cli"
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            ctx.use(depsCfg.cc_bootstrap)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.config) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires config") end
            for _, depId in ipairs(atomsDoc[key].deps or {}) do
                if not ctx.dep(depId) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires " .. depId) end
            end
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local exeExt = boot_lookup_os(art.exe_ext_by_os, osName)
            local mainExe = atomsDoc[key].exe_name .. exeExt
            local binDir = util.join(ctx.prefix, "bin")
            local finalBin = util.join(ctx.final_prefix, "bin")
            ctx.fs.mkdirs(binDir)
            ctx.fs.write(util.join(binDir, mainExe), tostring(art.formal_exe_marker))
            local binMap = { [atomsDoc[key].exe_name] = util.join(finalBin, mainExe) }
            for _, aliasName in ipairs(atomsDoc[key].aliases or {}) do
                local aExe = aliasName .. exeExt
                ctx.fs.write(util.join(binDir, aExe), tostring(art.formal_exe_marker))
                binMap[aliasName] = util.join(finalBin, aExe)
            end
            ctx.intent.record("atomic.link_exe", "bin/" .. mainExe, {
                version = ctx.version or macros.version,
                linked_deps = #(atomsDoc[key].deps or {}),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBin },
                bin_map = binMap,
                exports_link_artifacts = false,
                abi_requirements = boot_formal_abi(ctx, macros),
            }
    end

    function M.boot_meta_inputs(ctx)
            local macros = boot_load_macros(ctx)
            return { mode = ctx.mode or (ctx.doc and ctx.doc.default_mode), version = ctx.version or macros.version }
    end

    function M.boot_meta_build(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            if mode == "external" then
                local ext = ctx.use(depsCfg.external_channel)
                return ext.bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                local ch = ctx.use(chDef.plugin)
                return ch.install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package })
            end
            if mode == "source" then
                local cli = ctx.dep(depsCfg.cli)
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                }
            end
            error("E_MODE_UNSUPPORTED: ports/pkgconf does not support mode '" .. tostring(mode) .. "'")
    end

    function M.boot_meta_formal(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local extCfg = macros.external or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local exeExt = boot_lookup_os(art.exe_ext_by_os, osName)
            local ver = tostring(ctx.version or macros.version)

            if mode == "external" then
                ctx.use(depsCfg.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external pkgconf binary")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local wrapName = tostring(extCfg.wrapper_bin or art.exe_name) .. exeExt
                local simHostBin = util.join(extCfg.virtual_host_bin_dir, wrapName)
                ctx.fs.write(util.join(binDir, wrapName), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                local binMap = { [art.exe_name] = util.join(finalBin, wrapName) }
                for _, aliasName in ipairs(art.exe_aliases or {}) do
                    local aExe = aliasName .. exeExt
                    ctx.fs.write(util.join(binDir, aExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                    binMap[aliasName] = util.join(finalBin, aExe)
                end
                ctx.intent.record("external.bind", simHostBin, { binaries = extCfg.any_of_binaries, os = osName }, "ok")
                return { scope = "system", portable = false, actual_version = ver, external_origin = simHostBin, binaries = { finalBin }, bin_map = binMap }
            end

            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' requires --allow-host-install")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local mainExe = art.exe_name .. exeExt
                local simHostBin = util.join(chDef.virtual_host_bin_dir, mainExe)
                ctx.fs.write(util.join(binDir, mainExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                local binMap = { [art.exe_name] = util.join(finalBin, mainExe) }
                for _, aliasName in ipairs(art.exe_aliases or {}) do
                    local aExe = aliasName .. exeExt
                    ctx.fs.write(util.join(binDir, aExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                    binMap[aliasName] = util.join(finalBin, aExe)
                end
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), { package = pkgName }, "ok")
                return { scope = "system", portable = false, actual_version = ver, external_origin = simHostBin, binaries = { finalBin }, bin_map = binMap }
            end

            if mode == "source" then
                local cli = ctx.dep(depsCfg.cli)
                local markerPath = util.join(ctx.prefix, art.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(markerPath))
                ctx.fs.write(markerPath, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", depsCfg.cli, { has_cli = (cli ~= nil) }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                }
            end

            error("E_MODE_UNSUPPORTED: ports/pkgconf does not support mode '" .. tostring(mode) .. "'")
    end


    -- =====================================================================
    -- Atoms-yaml bootstrap family pipelines, os-variant form (cc[bootstrap]
    -- Boundary #32/#48; ninja-style families with os-specific sources/defines,
    -- feature-gated defines and stdlib-bearing ABI face). Reuses the boot_*
    -- loaders above; audit gate 172 delegation target for family _common.lua.
    -- =====================================================================
    local function osboot_target_os(ctx, macros)
        local defs = macros.abi_defaults or {}
        return (ctx.target_facts and ctx.target_facts.os) or defs.default_os
    end

    local function osboot_resolve_defines(ctx, macros)
        local d = macros.defines or {}
        local out = util.deepcopy(d.base or {})
        local osName = osboot_target_os(ctx, macros)
        if type(d[osName]) == "table" then
            for _, v in ipairs(d[osName]) do out[#out + 1] = v end
        end
        local af = ctx.active_features or {}
        if af.pselect and type(d.pselect) == "table" then
            for _, v in ipairs(d.pselect) do out[#out + 1] = v end
        end
        return out
    end

    local function osboot_sources(spec, osName)
        if type(spec.sources) == "table" and #spec.sources > 0 then
            return spec.sources
        end
        if osName == "windows" and type(spec.sources_windows) == "table" then
            return spec.sources_windows
        end
        return spec.sources_posix or {}
    end

    local function osboot_dep_ids(spec, osName)
        local out = {}
        for _, d in ipairs(spec.deps or {}) do
            if type(d) ~= "table" then
                out[#out + 1] = d
            elseif d.os == osName then
                out[#out + 1] = d.id
            end
        end
        return out
    end

    local function osboot_src_path(e) return type(e) == "table" and e.src or e end

    local function osboot_formal_abi(ctx, macros)
        local defs = macros.abi_defaults or {}
        local tgt = ctx.target_facts or {}
        local osName = tgt.os or defs.default_os
        local libc = tgt.libc or boot_lookup_os(defs.libc_by_os, osName)
        local stdlib = tgt.stdlib or boot_lookup_os(defs.stdlib_by_os, osName)
        local abi = { os = osName, arch = tgt.arch or defs.default_arch, libc = libc, stdlib = stdlib }
        if libc == boot_lookup_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
            abi.min_glibc = defs.min_glibc
        end
        return abi
    end

        local function osboot_resolve_atom(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local name = boot_atom_name(ctx)
            local spec = atomsDoc.atoms and atomsDoc.atoms[name]
            if type(spec) ~= "table" then error("E_PORT_MISSING_DATA_YAML: atom '" .. name .. "' missing in atoms.yaml") end
            return macros, name, spec
        end

    function M.osboot_headers_inputs(ctx)
            local macros = boot_load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, locked = true, digests = { src.sha256 } }
    end

    function M.osboot_headers_build(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local osName = osboot_target_os(ctx, macros)
            local hdrPaths = util.deepcopy(src.header_extract_paths or {})
            if osName == "windows" then
                for _, wh in ipairs(src.windows_header_extract_paths or {}) do hdrPaths[#hdrPaths + 1] = wh end
            end
            local ht = ctx.use(depsCfg.http_tar)
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = hdrPaths,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local dstDir = util.join(ctx.prefix, "include", art.header_subdir)
            ctx.fs.mkdirs(dstDir)
            for _, rel in ipairs(hdrPaths) do
                local sp = util.join(srcDir, rel)
                if ctx.fs.isfile(sp) then
                    ctx.fs.copy(sp, util.join(dstDir, util.basename(rel)))
                end
            end
            return {
                scope = "store",
                portable = true,
                includes = { util.join(ctx.final_prefix or ctx.prefix, "include", art.header_subdir) },
            }
    end

    function M.osboot_headers_formal(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.http_tar)
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local dstDir = util.join(ctx.prefix, "include", art.header_subdir)
            ctx.fs.mkdirs(dstDir)
            for _, rel in ipairs(src.header_extract_paths or {}) do
                ctx.fs.write(util.join(dstDir, util.basename(rel)), "/* formal header: " .. tostring(rel) .. " */\n")
            end
            ctx.intent.record("source.extract", util.join("include", art.header_subdir), {
                version = ctx.version or macros.version,
                sha256 = src.sha256,
                headers = #(src.header_extract_paths or {}),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                includes = { util.join(ctx.final_prefix, "include", art.header_subdir) },
            }
    end

    function M.osboot_atom_inputs(ctx)
            local macros, name, spec = osboot_resolve_atom(ctx)
            local src = macros.source or {}
            local osName = osboot_target_os(ctx, macros)
            return {
                version = ctx.version or macros.version,
                url = src.url,
                sha256 = src.sha256,
                atom = name,
                sources = osboot_sources(spec, osName),
                locked = true,
                digests = util.concat({ src.sha256 }, spec.defines and ctx.use(macros.deps.recipe).atomic.patch_digests(ctx, spec.sources) or {}),
            }
    end

    function M.osboot_atom_build(ctx)
            local macros, name, spec = osboot_resolve_atom(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local ht = ctx.use(depsCfg.http_tar)
            local hdr = assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers))
            local osName = osboot_target_os(ctx, macros)
            local relSrcs = osboot_sources(spec, osName)
            local extract = {}
            for _, e in ipairs(relSrcs) do extract[#extract + 1] = osboot_src_path(e) end
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = extract,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local fullSrcs = {}
            for _, e in ipairs(relSrcs) do
                local p = util.join(srcDir, osboot_src_path(e))
                if type(e) == "table" and e.patch then
                    -- §7.0.4: cut the shared file down to the functions this atom owns.
                    local atomic = ctx.use(depsCfg.recipe).atomic
                    local doc = atomic.read_family_yaml(ctx, e.patch)
                    p = atomic.patch_file_anchors(p, util.join(ctx.build_dir, "patched_src", e.src), doc.rules, { port = ctx.port_id, fs = ctx.fs })
                end
                fullSrcs[#fullSrcs + 1] = p
            end
            local libName = tostring(art.lib_prefix) .. name:gsub("%-", "_")
            local libFile = boot_lookup_os(art.static_lib_prefix_by_os, osName) .. libName .. boot_lookup_os(art.static_lib_ext_by_os, osName)
            local outLib = util.join(ctx.prefix, "lib", libFile)
            cc.static_lib({
                cxx = true,
                sources = fullSrcs,
                includes = util.concat(hdr.includes or {}, { util.join(srcDir, "src") }),
                defines = util.concat(osboot_resolve_defines(ctx, macros), spec.defines or {}),
                std = macros.cxx_std,
                pic = true,
                output = outLib,
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            })
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                includes = util.deepcopy(hdr.includes or {}),
                libdirs = { util.join(ctx.final_prefix or ctx.prefix, "lib") },
                libs = { libName },
            }
    end

    function M.osboot_atom_formal(ctx)
            local macros, name, spec = osboot_resolve_atom(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.cc_bootstrap)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.headers) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. name .. "' requires " .. tostring(depsCfg.headers))
            end
            for _, e in ipairs(spec.sources or {}) do
                if type(e) == "table" and e.patch then ctx.use(depsCfg.recipe).atomic.read_family_yaml(ctx, e.patch) end
            end
            for _, depId in ipairs(osboot_dep_ids(spec, osboot_target_os(ctx, macros))) do
                if not ctx.dep(depId) then
                    error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. name .. "' requires " .. tostring(depId))
                end
            end
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local osName = osboot_target_os(ctx, macros)
            local relSrcs = osboot_sources(spec, osName)
            local libName = tostring(art.lib_prefix) .. name:gsub("%-", "_")
            local libFile = boot_lookup_os(art.static_lib_prefix_by_os, osName) .. libName .. boot_lookup_os(art.static_lib_ext_by_os, osName)
            ctx.fs.mkdirs(util.join(ctx.prefix, "lib"))
            ctx.fs.write(util.join(ctx.prefix, "lib", libFile), tostring(art.formal_archive_header) .. "-- formal atom: " .. name .. "\n")
            ctx.intent.record("atomic.compile", "lib/" .. libFile, {
                atom = name,
                builder = depsCfg.cc_bootstrap,
                source_count = #relSrcs,
            }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { libName },
                abi_requirements = osboot_formal_abi(ctx, macros),
            }
    end

    function M.osboot_cli_inputs(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local src = macros.source or {}
            return {
                version = ctx.version or macros.version,
                url = src.url,
                sha256 = src.sha256,
                sources = atomsDoc.cli.sources,
                locked = true,
                digests = { src.sha256 },
            }
    end

    function M.osboot_cli_build(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local ht = ctx.use(depsCfg.http_tar)
            local hdr = assert(ctx.dep(depsCfg.headers), "missing headers dep")
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = atomsDoc.cli.sources,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local fullSrcs = {}
            for _, rel in ipairs(atomsDoc.cli.sources or {}) do fullSrcs[#fullSrcs + 1] = util.join(srcDir, rel) end
            local libDirs, libs = {}, {}
            for _, depId in ipairs(osboot_dep_ids(atomsDoc.cli, osboot_target_os(ctx, macros))) do
                local d = assert(ctx.dep(depId), "missing cli dep " .. depId)
                for _, ld in ipairs(d.libdirs or {}) do libDirs[#libDirs + 1] = ld end
                for _, l in ipairs(d.libs or {}) do libs[#libs + 1] = l end
            end
            local osName = osboot_target_os(ctx, macros)
            local exeExt = boot_lookup_os(art.exe_ext_by_os, osName)
            local mainExe = art.exe_name .. exeExt
            local outExe = util.join(ctx.prefix, "bin", mainExe)
            cc.executable({
                cxx = true,
                sources = fullSrcs,
                includes = util.concat(hdr.includes or {}, { util.join(srcDir, "src") }),
                defines = osboot_resolve_defines(ctx, macros),
                libdirs = util.uniq(libDirs),
                libs = libs,
                std = macros.cxx_std,
                output = outExe,
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            })
            local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBin },
                bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                exports_link_artifacts = false,
            }
    end

    function M.osboot_cli_formal(ctx)
            local macros = boot_load_macros(ctx)
            local atomsDoc = boot_load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.cc_bootstrap)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.headers) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires headers") end
            for _, depId in ipairs(osboot_dep_ids(atomsDoc.cli, osboot_target_os(ctx, macros))) do
                if not ctx.dep(depId) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires " .. depId) end
            end
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local osName = osboot_target_os(ctx, macros)
            local exeExt = boot_lookup_os(art.exe_ext_by_os, osName)
            local mainExe = art.exe_name .. exeExt
            local binDir = util.join(ctx.prefix, "bin")
            local finalBin = util.join(ctx.final_prefix, "bin")
            ctx.fs.mkdirs(binDir)
            ctx.fs.write(util.join(binDir, mainExe), tostring(art.formal_exe_marker))
            ctx.intent.record("atomic.link_exe", "bin/" .. mainExe, {
                version = ctx.version or macros.version,
                linked_deps = #osboot_dep_ids(atomsDoc.cli, osName),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBin },
                bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                exports_link_artifacts = false,
                abi_requirements = osboot_formal_abi(ctx, macros),
            }
    end

    function M.osboot_meta_inputs(ctx)
            local macros = boot_load_macros(ctx)
            return { mode = ctx.mode or (ctx.doc and ctx.doc.default_mode), version = ctx.version or macros.version }
    end

    function M.osboot_meta_build(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            if mode == "external" then
                local ext = ctx.use(depsCfg.external_channel)
                return ext.bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                local ch = ctx.use(chDef.plugin)
                return ch.install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package }, {
                    version_range = ctx.doc and ctx.doc.version_range,
                })
            end
            if mode == "source" then
                local cli = ctx.dep(depsCfg.cli)
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                    exports_link_artifacts = false,
                }
            end
            error("E_MODE_UNSUPPORTED: ports/ninja--ninja-build does not support mode '" .. tostring(mode) .. "'")
    end

    function M.osboot_meta_formal(ctx)
            local macros = boot_load_macros(ctx)
            local depsCfg = macros.deps or {}
            local art = macros.artifacts or {}
            local extCfg = macros.external or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            local osName = osboot_target_os(ctx, macros)
            local exeExt = boot_lookup_os(art.exe_ext_by_os, osName)
            local ver = tostring(ctx.version or macros.version)
            local mainExe = art.exe_name .. exeExt

            if mode == "external" then
                ctx.use(depsCfg.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external ninja binary")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local simHostBin = util.join(extCfg.virtual_host_bin_dir, mainExe)
                ctx.fs.write(util.join(binDir, mainExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                ctx.intent.record("external.bind", simHostBin, { binaries = extCfg.probe_binaries, os = osName }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = simHostBin,
                    binaries = { finalBin },
                    bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                    exports_link_artifacts = false,
                }
            end

            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' requires --allow-host-install")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local simHostBin = util.join(chDef.virtual_host_bin_dir, mainExe)
                ctx.fs.write(util.join(binDir, mainExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), { package = pkgName }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = simHostBin,
                    binaries = { finalBin },
                    bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                    exports_link_artifacts = false,
                }
            end

            if mode == "source" then
                local cli = ctx.dep(depsCfg.cli)
                local markerPath = util.join(ctx.prefix, art.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(markerPath))
                ctx.fs.write(markerPath, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", depsCfg.cli, { has_cli = (cli ~= nil) }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                    exports_link_artifacts = false,
                }
            end

            error("E_MODE_UNSUPPORTED: ports/ninja--ninja-build does not support mode '" .. tostring(mode) .. "'")
    end

    return M
end
