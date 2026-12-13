-- Lightweight Atomic Build Toolbox (`plugins/recipe/atomic.lua`)
-- (Boundaries #48, #49, #67: zero monolith configure, layered platform_macros.yaml inheritance,
-- pure relative Config.cmake with IMPORTED_SONAME & global guard, relocatable `.pc` via `${pcfiledir}/../..`).
local util = require("gcpkg.util")
local versionMod = require("gcpkg.version")
local log = require("gcpkg.log")

return function(scope, tc)
    local fs = scope:fs()
    local M = {}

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

    -- Boundary #67: Layered trait-inherited platform macro merger!
    -- Order: base -> posix -> kernel:<k> -> os:<os> -> libc:<c> -> bits:<n> -> endian:<e> -> family:<f> -> arch:<a> -> arch_abi:<abi> -> extra
    function M.resolve_platform_macros(tableDef, prof, extra)
        tableDef = tableDef or {}
        prof = prof or tc.target_profile()
        local out = {}
        local function apply(layer)
            if type(layer) ~= "table" then return end
            for k, v in pairs(layer) do
                if v == false or v == "__undef__" then
                    out[k] = false
                else
                    out[k] = v
                end
            end
        end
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
        local archAbi = prof.facts and prof.facts.arch_abi
        if archAbi and tableDef.arch_abi then apply(tableDef.arch_abi[archAbi]) end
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
        local base = (prof.os == "macos") and "@loader_path" or "$ORIGIN"
        local out = { base }
        for _, key in ipairs(util.uniq(depKeys or {})) do
            out[#out + 1] = base .. "/../../" .. tostring(key) .. "/lib"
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
        lines[#lines + 1] = "  if(NOT TARGET " .. target .. ")"
        lines[#lines + 1] = "    add_library(" .. target .. " " .. kind .. " IMPORTED)"
        local props = { 'INTERFACE_INCLUDE_DIRECTORIES "${_IMPORT_PREFIX}/include"' }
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
        if osName == "macos" then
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

    return M
end
