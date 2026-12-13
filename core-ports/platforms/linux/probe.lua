-- Linux OS host environment probe & standard OS/libc/C++/ISA/page-size ABI
-- comparison plugin (`core-ports/platforms/linux/probe.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local abi = require("gcpkg.abi")
local cxxRules = require("gcpkg.cxx_abi_rules")
local yaml = require("gcpkg.yaml")

local M = { name = "platform-linux", priority = 10, is_core_probe = true }

local _portDir = _G.GCPKG_PORT_DIR
local _pdef = nil
local function pdef()
    if _pdef then return _pdef end
    if _portDir then
        local p = util.join(_portDir, "features.yaml")
        if fs.isfile(p) then
            local ok, parsed = pcall(yaml.parse, fs.read(p) or "")
            if ok and type(parsed) == "table" and type(parsed.probe_defaults) == "table" then
                _pdef = parsed.probe_defaults
                return _pdef
            end
        end
    end
    _pdef = {}
    return _pdef
end

local function trim(s)
    return util.trim(tostring(s or ""))
end

local function arch_key(arch)
    local a = tostring(arch or ""):lower()
    local aliases = pdef().arch_aliases or {}
    return aliases[a] or a
end

local function detect_kernel_and_page(helpers)
    local kernel = trim(fs.read("/proc/sys/kernel/osrelease") or "")
    if kernel == "" then
        kernel = trim(helpers.capture_quiet({ "uname", "-r" }) or "")
    end
    local pageSize = tonumber(trim(helpers.capture_quiet({ "getconf", "PAGESIZE" }) or "")) or tonumber(pdef().page_size) or 4096
    return kernel, pageSize
end

local function detect_cpu_flags(arch)
    local flags = {}
    local txt = fs.read("/proc/cpuinfo")
    if txt then
        local line = txt:match("flags%s*:%s*([^\r\n]+)")
                  or txt:match("Features%s*:%s*([^\r\n]+)")
        if line then
            for tok in line:gmatch("%S+") do
                flags[tok:lower()] = true
            end
        end
    end
    local level = cxxRules.detect_cpu_level(flags, arch)
    return level, flags
end

local function expand_system_lib_dirs(arch, rules)
    local multiarchMap = rules.multiarch_map or rules.linux_multiarch or {}
    local multiarch = multiarchMap[arch_key(arch)] or (arch .. "-linux-gnu")
    local dirs, seen = {}, {}
    for _, tmpl in ipairs(rules.system_lib_dirs or rules.linux_lib_dirs or {}) do
        local d = tostring(tmpl):gsub("{multiarch}", multiarch)
        if not seen[d] then
            seen[d] = true
            dirs[#dirs + 1] = d
        end
    end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.runtime_search_dirs) == "function" then
        for _, d in ipairs(tc.runtime_search_dirs() or {}) do
            if not seen[d] then
                seen[d] = true
                dirs[#dirs + 1] = d
            end
        end
    end
    return dirs
end

local function detect_libc(osName, arch, rules, helpers)
    local osDef = (rules.defaults_by_os or {})[osName] or {}
    local aKey = arch_key(arch)
    local runtimes = rules.libc_runtimes or {}
    local foundInterps = {}
    for flavor, rt in pairs(runtimes) do
        if type(rt) == "table" then
            local cands = {}
            if type(rt.host_interps) == "table" and type(rt.host_interps[aKey]) == "table" then
                for _, c in ipairs(rt.host_interps[aKey]) do cands[#cands + 1] = c end
            end
            if type(rt.host_interp_template) == "string" then
                cands[#cands + 1] = rt.host_interp_template:gsub("{arch}", arch)
                if aKey ~= arch then
                    cands[#cands + 1] = rt.host_interp_template:gsub("{arch}", aKey)
                end
            end
            for _, cand in ipairs(cands) do
                if fs.isfile(cand) then
                    foundInterps[flavor] = cand
                    break
                end
            end
        end
    end

    local function interp_for(flavor)
        if foundInterps[flavor] then return foundInterps[flavor] end
        local rt = runtimes[flavor]
        if type(rt) == "table" then
            if type(rt.default_interp) == "table" and rt.default_interp[aKey] then
                return rt.default_interp[aKey]
            end
            if type(rt.host_interp_template) == "string" then
                return rt.host_interp_template:gsub("{arch}", arch)
            end
        end
        return nil
    end

    local out = helpers.capture_quiet({ "ldd", "--version" }, true)
    if out then
        local low = out:lower()
        for flavor, _ in pairs(runtimes) do
            if flavor ~= (osDef.libc or "") and low:find(flavor, 1, true) then
                local ver = out:match("Version%s+([%d%.]+)") or out:match("([%d]+%.[%d%.]+)")
                return flavor, ver, interp_for(flavor)
            end
        end
        local defFlavor = osDef.libc or cxxRules.default_libc_for_os(osName)
        local firstLine = out:match("^([^\r\n]+)") or out
        local ver = firstLine:match("([23]%.%d+[%.%d]*)%s*$")
                 or firstLine:match("%)%s+([%d%.]+)")
        if ver then
            return defFlavor, ver, interp_for(defFlavor)
        end
    end

    local gc = helpers.capture_quiet({ "getconf", "GNU_LIBC_VERSION" })
    if gc then
        local flavor, ver = gc:match("(%S+)%s+([%d%.]+)")
        if flavor and ver then
            flavor = (rules.libc_aliases or {})[flavor:lower()] or flavor:lower()
            return flavor, ver, interp_for(flavor)
        end
    end

    local defFlavor = osDef.libc or cxxRules.default_libc_for_os(osName)
    if not foundInterps[defFlavor] then
        for flavor, interp in pairs(foundInterps) do
            return flavor, nil, interp
        end
    end
    return defFlavor, nil, interp_for(defFlavor)
end

local function detect_cxx_runtimes(arch, rules, helpers)
    local stdlibRts = rules.stdlib_runtimes or {}
    local presence = {}
    local maxVersions = {}
    local libDirs = expand_system_lib_dirs(arch, rules)

    for stdName, rt in pairs(stdlibRts) do
        if type(rt) == "table" then
            local foundPath = nil
            if type(rt.linux_soname) == "string" then
                for _, dir in ipairs(libDirs) do
                    local cand = util.join(dir, rt.linux_soname)
                    if fs.isfile(cand) then
                        foundPath = cand
                        break
                    end
                end
            end
            if rt.host_presence_field then
                presence[rt.host_presence_field] = (foundPath ~= nil)
            end
            if foundPath and type(rt.symbol_prefix) == "string" and rt.symbol_prefix ~= "" then
                local out = helpers.capture_quiet({ "strings", foundPath })
                if out then
                    local pat = rt.symbol_prefix:gsub("([^%w])", "%%%1") .. "(%d+%.%d+[%.%d]*)"
                    local best = nil
                    for ver in out:gmatch(pat) do
                        best = abi.max_version(best, ver)
                    end
                    if best then
                        maxVersions[stdName] = best
                        if rt.host_max_symbol_field then
                            presence[rt.host_max_symbol_field] = best
                        end
                    end
                end
            end
        end
    end
    return presence, maxVersions
end

function M.probe(facts, helpers)
    local rules = cxxRules.rules()
    local osName = facts.os or "linux"
    local arch = facts.arch
    local kernel, pageSize = detect_kernel_and_page(helpers)
    local libc, libcVer, interp = detect_libc(osName, arch, rules, helpers)
    local cpuLevel, cpuFlags = detect_cpu_flags(arch)
    local rtFields, maxStdVersions = detect_cxx_runtimes(arch, rules, helpers)

    facts.kernel_version = kernel
    facts.page_size = pageSize
    facts.libc = libc
    facts.libc_version = libcVer
    facts.interp = interp
    facts.cxx_stdlib = cxxRules.default_cxx_stdlib_for_os(osName)
    facts.max_stdlib_versions = maxStdVersions
    facts.cpu_level = cpuLevel
    facts.cpu_flags = cpuFlags
    for k, v in pairs(rtFields) do facts[k] = v end
end

function M.compact(facts, out)
    local rules = cxxRules.rules()
    local highlights = {}
    for _, f in ipairs(rules.isa_highlights or {}) do
        if facts.cpu_flags and facts.cpu_flags[f] then
            highlights[#highlights + 1] = f
        end
    end
    out.kernel_version = facts.kernel_version
    out.page_size = facts.page_size
    out.libc = facts.libc
    out.libc_version = facts.libc_version
    out.interp = facts.interp
    out.cxx_stdlib = facts.cxx_stdlib
    out.max_stdlib_versions = facts.max_stdlib_versions
    out.cpu_level = facts.cpu_level
    out.cpu_highlights = highlights
    for _, rt in pairs(rules.stdlib_runtimes or {}) do
        if type(rt) == "table" then
            if rt.host_presence_field and facts[rt.host_presence_field] ~= nil then
                out[rt.host_presence_field] = facts[rt.host_presence_field]
            end
            if rt.host_max_symbol_field and facts[rt.host_max_symbol_field] ~= nil then
                out[rt.host_max_symbol_field] = facts[rt.host_max_symbol_field]
            end
        end
    end
end

function M.format_summary(facts)
    local rules = cxxRules.rules()
    local rtParts = {}
    for _, stdName in ipairs(util.keys(rules.stdlib_runtimes or {})) do
        local rt = rules.stdlib_runtimes[stdName]
        if type(rt) == "table" then
            if rt.host_max_symbol_field then
                local symPfx = rt.symbol_prefix or ""
                rtParts[#rtParts + 1] = stdName .. "(max " .. symPfx .. tostring(facts[rt.host_max_symbol_field] or "?") .. ")"
            elseif rt.host_presence_field then
                rtParts[#rtParts + 1] = stdName .. "=" .. (facts[rt.host_presence_field] and "available" or "not-found-on-host")
            end
        end
    end
    return table.concat({
        "os/arch      : " .. tostring(facts.os) .. "/" .. tostring(facts.arch)
            .. " (kernel " .. tostring(facts.kernel_version or "?")
            .. ", page=" .. tostring(facts.page_size or 4096) .. "B)",
        "libc         : " .. tostring(facts.libc) .. " " .. tostring(facts.libc_version or "?")
            .. " (interp=" .. tostring(facts.interp or "none") .. ")",
        "c++ runtimes : " .. (#rtParts > 0 and table.concat(rtParts, ", ") or tostring(facts.cxx_stdlib or "unknown")),
        "cpu isa      : " .. tostring(facts.cpu_level or "baseline"),
    }, "\n")
end

function M.abi_compare(manifest, targetHost, opts, helpers)
    local rules = cxxRules.rules()
    local audit = manifest.binary_audit or manifest.elf_audit or {}
    local artAbi = manifest.abi or {}
    local surface = helpers.surface

    local artOs = tostring(artAbi.os or "linux"):lower()
    local artArch = tostring(artAbi.arch or "x86_64"):lower()
    local tgtOs = tostring(targetHost.os or artOs):lower()
    local tgtArch = tostring(targetHost.arch or artArch):lower()
    if artOs ~= tgtOs or artArch ~= tgtArch then
        helpers.fail("E_OS_ARCH_MISMATCH",
            string.format("artifact %s/%s != target %s/%s", artOs, artArch, tgtOs, tgtArch))
    end

    local artLibc = artAbi.libc or (audit.libc_flavors and audit.libc_flavors[1])
    local tgtLibc = targetHost.libc
    local binCount = tonumber(audit.binary_count) or tonumber(audit.elf_count) or 0
    local isStaticOnly = (audit.static_only == true) and binCount > 0
        and (type(manifest.libs) ~= "table" or #manifest.libs == 0)

    if not isStaticOnly and artLibc and tgtLibc and artLibc ~= tgtLibc then
        helpers.fail("E_LIBC_MISMATCH",
            string.format("artifact libc=%s is ABI-incompatible with target libc=%s", artLibc, tgtLibc))
    end
    local libcRt = artLibc and (rules.libc_runtimes or {})[artLibc] or nil
    if not isStaticOnly and libcRt and libcRt.version_floor == true and artLibc == tgtLibc then
        local reqVer = (audit.max_libc_versions and audit.max_libc_versions[artLibc])
                    or audit.max_glibc or artAbi.libc_version
        local hostVer = targetHost.libc_version
        if reqVer and hostVer and abi.cmp_version(reqVer, hostVer) > 0 then
            local symPfx = libcRt.symbol_prefix or (tostring(artLibc):upper() .. "_")
            helpers.fail("E_GLIBC_VERSION_TOO_NEW",
                string.format("artifact requires %s%s > target host %s %s",
                    symPfx, reqVer, tostring(tgtLibc), hostVer))
        end
    end

    local stdlibRts = rules.stdlib_runtimes or {}
    if surface == "cxx" and artAbi.cxx_stdlib then
        local rt = stdlibRts[artAbi.cxx_stdlib]
        if opts.require_cxx_stdlib and artAbi.cxx_stdlib ~= opts.require_cxx_stdlib then
            helpers.fail("E_CXX_STDLIB_MISMATCH",
                string.format("artifact cxx_stdlib=%s != required %s", artAbi.cxx_stdlib, opts.require_cxx_stdlib))
        elseif rt and rt.coexists_when_present and rt.host_presence_field then
            if targetHost[rt.host_presence_field] == false then
                helpers.fail("E_CXX_STDLIB_MISMATCH",
                    "artifact uses " .. tostring(artAbi.cxx_stdlib) .. " but target host has no runtime installed")
            end
        elseif targetHost.cxx_stdlib and artAbi.cxx_stdlib ~= targetHost.cxx_stdlib then
            helpers.fail("E_CXX_STDLIB_MISMATCH",
                string.format("artifact cxx_stdlib=%s != target %s", artAbi.cxx_stdlib, targetHost.cxx_stdlib))
        end
    end
    for stdName, rt in pairs(stdlibRts) do
        if type(rt) == "table" and rt.host_max_symbol_field then
            local field = rt.host_max_symbol_field
            local reqSym = (audit.max_stdlib_versions and audit.max_stdlib_versions[stdName])
                        or audit[field]
            local hostSym = (targetHost.max_stdlib_versions and targetHost.max_stdlib_versions[stdName])
                         or targetHost[field]
            if reqSym and hostSym and abi.cmp_version(reqSym, hostSym) > 0 then
                local symPfx = rt.symbol_prefix or ""
                helpers.fail("E_GLIBCXX_TOO_NEW",
                    string.format("artifact requires %s%s > target %s %s%s",
                        symPfx, reqSym, stdName, symPfx, hostSym))
            end
        end
    end

    local reqIsa = artAbi.isa or "baseline"
    if audit.isa_levels and #audit.isa_levels > 0 then
        for _, lvl in ipairs(audit.isa_levels) do
            if cxxRules.isa_rank(lvl, artArch) > cxxRules.isa_rank(reqIsa, artArch) then
                reqIsa = lvl
            end
        end
    end
    local archSpec = (rules.isa_arches or {})[arch_key(artArch)]
    local defaultArchCap = (archSpec and archSpec.default_level) or "baseline"
    local isaOk, isaErr = cxxRules.isa_compatible(
        reqIsa, artAbi.cpu_flags,
        targetHost.cpu_level or defaultArchCap,
        targetHost.cpu_flags, artArch
    )
    if not isaOk then
        helpers.fail("E_ISA_INCOMPATIBLE", isaErr)
    end

    local builtPageSize = manifest.host_page_size or (manifest.host_profile and manifest.host_profile.page_size)
    if manifest.page_size_sensitive and builtPageSize and targetHost.page_size and
       tonumber(builtPageSize) ~= tonumber(targetHost.page_size) then
        helpers.fail("E_PAGE_SIZE_MISMATCH",
            string.format("artifact built for page_size=%s != target %s",
                tostring(builtPageSize), tostring(targetHost.page_size)))
    end

    return false
end

return M
