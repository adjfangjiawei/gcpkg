-- External Host Binary/SDK Binder & Package-Scoped Shadow Projector (Boundaries #2, #12, #43, #44, #79, #84).
-- Architectural iron laws:
--   1. NEVER exports bare `/usr/bin`, `/bin`, `/usr/include`, or `/usr/lib`!
--   2. For every explicitly declared binary, creates an isolated thin wrapper inside
--      `<ctx.prefix>/bin/<name>` (`exec '/abs/real/path' "$@"`) that preserves real
--      `argv[0]` (so Clang locates `../lib/clang/N`), plus records `bin_map[name] = absPath`.
--   3. Phase B `probe_binding()` shares the EXACT candidate/SDK/version selection logic with
--      Phase C `bind_external()` so `BindingHash` and `OutputKey` never drift!
--   4. For package-scoped OS channels (`apt`/`dnf`/`pacman`/`apk`/`brew`/`zypper`/`pkg`/...),
--      projects ONLY files owned by that exact package (following split `-dev` `.so` symlinks
--      into their runtime SONAME targets) into `<ctx.prefix>/{include,lib,bin}` and rewrites
--      `.pc` `prefix=` to `${pcfiledir}/../..`.
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local version = require("gcpkg.version")

local function is_bare_system_dir(p)
    local n = tostring(p or ""):gsub("\\", "/"):gsub("/+$", ""):lower()
    for _, bad in ipairs({
        "", "/", "/usr", "/usr/include", "/usr/lib", "/usr/lib64", "/usr/bin", "/bin",
        "/lib", "/lib64", "/usr/local", "/usr/local/include", "/usr/local/lib",
        "/opt/homebrew", "/opt/homebrew/include", "/opt/homebrew/lib",
    }) do
        if n == bad then return true end
    end
    if n:match("^/usr/include/[%w_]+%-linux%-[%w_]+$") or n:match("^/usr/lib/[%w_]+%-linux%-[%w_]+$") then
        return true
    end
    return false
end

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

local function safe_getenv(k)
    local ok, v = pcall(os.getenv, k)
    if ok and type(v) == "string" and v ~= "" then return v end
    return nil
end

return {
    init = function(scope, _)
        local fs = scope:fs()
        local isWin = (util.path_sep() == ";")

        local function write_thin_wrapper(dstBinDir, name, realAbsPath)
            fs.mkdirs(dstBinDir)
            if isWin then
                local stem = tostring(name):gsub("%.exe$", ""):gsub("%.cmd$", ""):gsub("%.bat$", "")
                local cmdPath = util.join(dstBinDir, stem .. ".cmd")
                fs.write(cmdPath, "@echo off\r\n\"" .. realAbsPath:gsub("/", "\\") .. "\" %*\r\n")
                return cmdPath
            else
                local shPath = util.join(dstBinDir, name)
                fs.write(shPath, "#!/bin/sh\nexec " .. shquote(realAbsPath) .. " \"$@\"\n")
                pcall(fs.chmod, shPath, 493) -- 0755
                return shPath
            end
        end

        local _resolveCache = {}
        local _hostSearchDirs = nil
        local function get_host_search_dirs()
            if _hostSearchDirs ~= nil then return _hostSearchDirs end
            local out = {}
            local hostPath = safe_getenv("PATH") or ""
            for _, d in ipairs(util.split_path_list(hostPath)) do
                if d ~= "" then out[#out + 1] = d end
            end
            if not isWin then
                for _, d in ipairs({ "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin" }) do
                    out[#out + 1] = d
                end
            end
            _hostSearchDirs = util.uniq(out)
            return _hostSearchDirs
        end

        local function build_search_dirs(extraDirs, strictOnly)
            local searchDirs = {}
            for _, d in ipairs(extraDirs or {}) do
                if type(d) == "string" and d ~= "" then searchDirs[#searchDirs + 1] = d end
            end
            if not strictOnly then
                for _, d in ipairs(get_host_search_dirs()) do
                    searchDirs[#searchDirs + 1] = d
                end
            end
            return util.uniq(searchDirs)
        end

        local function find_all_binaries(name, extraDirs, strictOnly)
            local exts = isWin and { "", ".exe", ".cmd", ".bat" } or { "" }
            local searchDirs = build_search_dirs(extraDirs, strictOnly)
            local found, seenReal = {}, {}
            for _, dir in ipairs(searchDirs) do
                for _, ext in ipairs(exts) do
                    local cand = util.join(dir, name .. ext)
                    if fs.isfile(cand) then
                        -- Preserve multi-call symlink leaf basename (e.g., `clang++ -> clang`,
                        -- `ld.lld -> lld`, `llvm-ranlib -> llvm-ar`) while canonicalizing the parent dir!
                        local dirReal = fs.realpath(util.dirname(cand)) or util.dirname(cand)
                        local preserved = util.join(dirReal, util.basename(cand))
                        if not seenReal[preserved] then
                            seenReal[preserved] = true
                            found[#found + 1] = preserved
                        end
                    end
                end
            end
            return found
        end

        local function find_binary(name, extraDirs, strictOnly)
            local exts = isWin and { "", ".exe", ".cmd", ".bat" } or { "" }
            local searchDirs = build_search_dirs(extraDirs, strictOnly)
            for _, dir in ipairs(searchDirs) do
                for _, ext in ipairs(exts) do
                    local cand = util.join(dir, name .. ext)
                    if fs.isfile(cand) then
                        local dirReal = fs.realpath(util.dirname(cand)) or util.dirname(cand)
                        return util.join(dirReal, util.basename(cand))
                    end
                end
            end
            return nil
        end

        local function probe_bin_version(binPath, spec)
            if type(spec.version_cmd) ~= "table" or #spec.version_cmd == 0 then return nil end
            local cmd = util.deepcopy(spec.version_cmd)
            cmd[1] = binPath
            if type(scope.register_allowed_exec) == "function" then
                scope:register_allowed_exec(binPath)
            end
            local out, code = scope:capture(cmd, { clean_env = true })
            if code == 0 and out then
                local pat = spec.version_pattern or "(%d+%.%d+[%.%d]*)"
                return tostring(out):match(pat)
            end
            return nil
        end

        -- Shared deterministic resolution of SDK root & candidate binaries used by BOTH
        -- Phase B `probe_binding` (read-only) and Phase C `bind_external` (prefix projection).
        local function resolve_candidates(ctx, spec, strictErrors)
            spec = spec or {}
            local extOpts = (type(ctx and ctx.ext_opts) == "table") and ctx.ext_opts or {}
            local verReqs = (type(ctx and ctx.version_reqs) == "table") and ctx.version_reqs or {}
            local cacheKey = util.canonical_hash("gcpkg.ext_probe.v1", {
                port_id = tostring(ctx and ctx.port_id or ""),
                ext_opts = extOpts,
                ver_reqs = verReqs,
                spec = spec,
            })
            local cached = _resolveCache[cacheKey]
            if cached and cached.installed == true then
                return cached
            end
            local searchDirs = {}
            local strictSearch = false

            local sdkRoot = nil
            if type(extOpts.ext_root) == "string" and extOpts.ext_root ~= "" then
                if not fs.isdir(extOpts.ext_root) then
                    if strictErrors then
                        error("E_EXTERNAL_TOOL_MISSING: explicit ext_root directory does not exist: " .. extOpts.ext_root)
                    end
                    return { installed = false }
                end
                sdkRoot = fs.realpath(extOpts.ext_root) or extOpts.ext_root
                strictSearch = true
            end
            if not sdkRoot and spec.env then
                local envList = type(spec.env) == "table" and spec.env or { spec.env }
                for _, e in ipairs(envList) do
                    local v = safe_getenv(e)
                    if v and fs.isdir(v) then sdkRoot = fs.realpath(v) or v; break end
                end
            end
            if not sdkRoot and type(spec.root_candidates) == "table" then
                for _, cand in ipairs(spec.root_candidates) do
                    if fs.isdir(cand) then sdkRoot = fs.realpath(cand) or cand; break end
                end
            end
            if sdkRoot then
                searchDirs[#searchDirs + 1] = util.join(sdkRoot, spec.bin_subdir or "bin")
                searchDirs[#searchDirs + 1] = sdkRoot
            end
            if not strictSearch then
                for _, d in ipairs(spec.search_dirs or {}) do
                    searchDirs[#searchDirs + 1] = d
                end
            end

            local primaryDir = nil
            local function pick_binary(bName, isPrimary)
                if type(extOpts.ext_bin) == "string" and extOpts.ext_bin ~= "" then
                    if not fs.isfile(extOpts.ext_bin) then
                        if strictErrors then
                            error("E_EXTERNAL_TOOL_MISSING: explicit ext_bin does not exist: " .. extOpts.ext_bin)
                        end
                        return nil
                    end
                    local extBase = util.basename(extOpts.ext_bin):gsub("%.exe$", ""):gsub("%.cmd$", ""):gsub("%.bat$", "")
                    local dirReal = fs.realpath(util.dirname(extOpts.ext_bin)) or util.dirname(extOpts.ext_bin)
                    if isPrimary or extBase == bName then
                        return util.join(dirReal, util.basename(extOpts.ext_bin))
                    end
                    local sib = find_all_binaries(bName, { dirReal }, true)
                    if #sib > 0 then return sib[1] end
                end
                local verTarget = (type(spec.version_cmd) == "table" and #spec.version_cmd > 0) and spec.version_cmd[1] or nil
                local effRange = spec.version_range or (ctx and ctx.doc and ctx.doc.version_range) or nil
                local needsVerProbe = verTarget ~= nil and (verTarget == bName or (verTarget == "@first" and isPrimary))
                    and (#verReqs > 0 or effRange ~= nil)
                if not needsVerProbe then
                    if not isPrimary and primaryDir then
                        local sib = find_binary(bName, { primaryDir }, true)
                        if sib then return sib end
                    end
                    return find_binary(bName, searchDirs, strictSearch)
                end
                -- Priority-ordered early-exit version probe: check directories in precedence order
                -- (`spec.search_dirs` -> `$PATH` -> standard dirs) and return the first candidate
                -- satisfying `verReqs` & `effRange` without scanning all remaining PATH entries!
                local exts = isWin and { "", ".exe", ".cmd", ".bat" } or { "" }
                local dirs = build_search_dirs(searchDirs, strictSearch)
                local seenReal = {}
                local seenSummary = {}
                for _, dir in ipairs(dirs) do
                    for _, ext in ipairs(exts) do
                        local cand = util.join(dir, bName .. ext)
                        if fs.isfile(cand) then
                            local dirReal = fs.realpath(util.dirname(cand)) or util.dirname(cand)
                            local cp = util.join(dirReal, util.basename(cand))
                            if not seenReal[cp] then
                                seenReal[cp] = true
                                local pv = probe_bin_version(cp, spec)
                                seenSummary[#seenSummary + 1] = cp .. "=" .. tostring(pv or "?")
                                local okReqs = pv and (#verReqs == 0 or version.satisfies_all(pv, verReqs))
                                local okRange = pv and (not effRange or version.satisfies(pv, effRange))
                                if okReqs and okRange then
                                    return cp, pv
                                end
                            end
                        end
                    end
                end
                return nil, nil, seenSummary
            end

            local binMap = {}
            local missingBins = {}
            local mismatchedDesc = {}
            local probedBestVer = nil
            for idx, bName in ipairs(spec.binaries or {}) do
                local realPath, pv, seen = pick_binary(bName, idx == 1)
                if realPath then
                    binMap[bName] = realPath
                    if idx == 1 then primaryDir = util.dirname(realPath) end
                    if pv and not probedBestVer then probedBestVer = pv end
                else
                    missingBins[#missingBins + 1] = bName
                    if seen then for _, s in ipairs(seen) do mismatchedDesc[#mismatchedDesc + 1] = s end end
                end
            end
            if #missingBins > 0 and spec.optional_binaries ~= true then
                if strictErrors then
                    if #mismatchedDesc > 0 then
                        error("E_CHANNEL_VERSION_MISMATCH: external '" .. tostring(ctx and ctx.port_id)
                              .. "' found host binaries [" .. table.concat(mismatchedDesc, ", ")
                              .. "] but none satisfied version constraints [" .. table.concat(verReqs, ", ") .. "]")
                    end
                    error("E_EXTERNAL_TOOL_MISSING: required external host binary not found: "
                          .. table.concat(missingBins, ", "))
                end
                return { installed = false }
            end

            if type(spec.any_of_binaries) == "table" and #spec.any_of_binaries > 0 then
                local foundAny = false
                if type(extOpts.ext_bin) == "string" and extOpts.ext_bin ~= "" then
                    local realPath, pv, seen = pick_binary(spec.any_of_binaries[1], true)
                    if realPath then
                        binMap[spec.any_of_binaries[1]] = realPath
                        if not primaryDir then primaryDir = util.dirname(realPath) end
                        if pv and not probedBestVer then probedBestVer = pv end
                        foundAny = true
                    elseif seen then
                        for _, s in ipairs(seen) do mismatchedDesc[#mismatchedDesc + 1] = s end
                    end
                else
                    -- Directory-ordered search respects `$PATH` precedence (e.g. Homebrew `gtar` before `/usr/bin/tar`)
                    -- while stopping as soon as a matching binary is found instead of scanning missing aliases across all PATH dirs!
                    local exts = isWin and { "", ".exe", ".cmd", ".bat" } or { "" }
                    local dirs = build_search_dirs(searchDirs, strictSearch)
                    local effRange = spec.version_range or (ctx and ctx.doc and ctx.doc.version_range) or nil
                    local verTarget = (type(spec.version_cmd) == "table" and #spec.version_cmd > 0) and spec.version_cmd[1] or nil
                    for _, dir in ipairs(dirs) do
                        for _, bName in ipairs(spec.any_of_binaries) do
                            for _, ext in ipairs(exts) do
                                local cand = util.join(dir, bName .. ext)
                                if fs.isfile(cand) then
                                    local dirReal = fs.realpath(util.dirname(cand)) or util.dirname(cand)
                                    local cp = util.join(dirReal, util.basename(cand))
                                    local needProbe = verTarget ~= nil and (#verReqs > 0 or effRange ~= nil)
                                    if needProbe then
                                        local pv = probe_bin_version(cp, spec)
                                        local okReqs = pv and (#verReqs == 0 or version.satisfies_all(pv, verReqs))
                                        local okRange = pv and (not effRange or version.satisfies(pv, effRange))
                                        if okReqs and okRange then
                                            binMap[bName] = cp
                                            if not primaryDir then primaryDir = dirReal end
                                            probedBestVer = pv
                                            foundAny = true
                                            break
                                        else
                                            mismatchedDesc[#mismatchedDesc + 1] = cp .. "=" .. tostring(pv or "?")
                                        end
                                    else
                                        binMap[bName] = cp
                                        if not primaryDir then primaryDir = dirReal end
                                        foundAny = true
                                        break
                                    end
                                end
                            end
                            if foundAny then break end
                        end
                        if foundAny then break end
                    end
                end
                if not foundAny then
                    if strictErrors then
                        if #mismatchedDesc > 0 then
                            error("E_CHANNEL_VERSION_MISMATCH: external '" .. tostring(ctx and ctx.port_id)
                                  .. "' found host binaries [" .. table.concat(mismatchedDesc, ", ")
                                  .. "] but none satisfied version constraints [" .. table.concat(verReqs, ", ") .. "]")
                        end
                        error("E_EXTERNAL_TOOL_MISSING: none of the required external host binaries found: "
                              .. table.concat(spec.any_of_binaries, ", "))
                    end
                    return { installed = false }
                end
            end

            local optBinList = {}
            if type(spec.optional_binaries_list) == "table" then
                for _, b in ipairs(spec.optional_binaries_list) do optBinList[#optBinList + 1] = b end
            end
            if type(spec.optional_binaries) == "table" then
                for _, b in ipairs(spec.optional_binaries) do optBinList[#optBinList + 1] = b end
            end
            local optSearchDirs = {}
            if primaryDir then optSearchDirs[#optSearchDirs + 1] = primaryDir end
            for _, d in ipairs(searchDirs) do optSearchDirs[#optSearchDirs + 1] = d end
            if not isWin and not strictSearch then
                for _, d in ipairs({ "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin" }) do
                    optSearchDirs[#optSearchDirs + 1] = d
                end
            end
            optSearchDirs = util.uniq(optSearchDirs)
            local optStrict = (primaryDir ~= nil) and (not isWin)
            for _, bName in ipairs(optBinList) do
                local realPath = find_binary(bName, optSearchDirs, optStrict or strictSearch)
                if realPath then binMap[bName] = realPath end
            end
            if spec.require_at_least_one == true and next(binMap) == nil then
                if strictErrors then
                    local expected = util.concat(spec.binaries or {}, spec.any_of_binaries or {}, spec.optional_binaries_list or {})
                    error("E_EXTERNAL_TOOL_MISSING: no matching external host binary found (checked: "
                          .. table.concat(expected, ", ") .. ")")
                end
                return { installed = false }
            end
            if next(binMap) == nil and not sdkRoot then
                return { installed = false }
            end

            local actualVer = probedBestVer or spec.version or (ctx and ctx.version)
            local probedVer = (probedBestVer ~= nil)
            if not probedVer and type(spec.version_cmd) == "table" and #spec.version_cmd > 0 then
                local cmd = util.deepcopy(spec.version_cmd)
                if binMap[cmd[1]] then
                    cmd[1] = binMap[cmd[1]]
                elseif cmd[1] == "@first" then
                    for _, k in ipairs(util.keys(binMap)) do cmd[1] = binMap[k]; break end
                end
                if cmd[1] and util.isabs(cmd[1]) and fs.isfile(cmd[1]) then
                    local parsed = probe_bin_version(cmd[1], spec)
                    if parsed then actualVer = parsed; probedVer = true end
                end
            end

            local origin = sdkRoot
            local primaryDigest = nil
            local binDigests = {}
            for _, k in ipairs(util.keys(binMap)) do
                if not origin then origin = binMap[k] end
                local okD, d = pcall(fs.sha256_file, binMap[k])
                if okD and type(d) == "string" and d ~= "" then
                    binDigests[k] = d
                    if not primaryDigest then primaryDigest = d end
                end
            end
            local res = {
                installed = true,
                sdk_root = sdkRoot,
                bin_map = binMap,
                actual_version = actualVer,
                probed_ver = probedVer,
                origin = origin,
                primary_digest = primaryDigest,
                digests = binDigests,
            }
            _resolveCache[cacheKey] = res
            return res
        end

        -- Read-only Stage-0 host binary/SDK binding with multi-instance external coexistence.
        local function bind_external(ctx, spec)
            spec = spec or {}
            local resolved = resolve_candidates(ctx, spec, true)
            local prefix = ctx.prefix
            local binDir = util.join(prefix, "bin")
            local binMap = resolved.bin_map or {}
            local liveness = {}

            for _, bName in ipairs(util.keys(binMap)) do
                local realPath = binMap[bName]
                write_thin_wrapper(binDir, bName, realPath)
                liveness[#liveness + 1] = realPath
            end

            local effRange = spec.version_range or (resolved.probed_ver and ctx.doc and ctx.doc.version_range) or nil
            if effRange and resolved.actual_version then
                if not version.satisfies(resolved.actual_version, effRange) then
                    error("E_CHANNEL_VERSION_MISMATCH: external '" .. tostring(ctx.port_id)
                          .. "' has host version " .. tostring(resolved.actual_version)
                          .. " outside required range " .. tostring(effRange))
                end
            end

            -- Project optional SDK include/lib subtrees into isolated prefix (supporting >1 entry!)
            -- Boundary #2/#43 iron law: NEVER symlink bare `/usr/include` or `/usr/lib`!
            local includes, libdirs = {}, {}
            if resolved.sdk_root and not is_bare_system_dir(resolved.sdk_root) then
                for idx, rel in ipairs(spec.includes or {}) do
                    local srcInc = util.isabs(rel) and rel or util.join(resolved.sdk_root, rel)
                    if fs.isdir(srcInc) and not is_bare_system_dir(srcInc) then
                        local dstName = (idx == 1) and "include" or ("include_" .. tostring(idx))
                        local dstInc = util.join(prefix, dstName)
                        if not fs.exists(dstInc) then
                            fs.symlink(srcInc, dstInc, { allow_external_target = true })
                        end
                        includes[#includes + 1] = dstInc
                        liveness[#liveness + 1] = srcInc
                    end
                end
                for idx, rel in ipairs(spec.libdirs or {}) do
                    local srcLib = util.isabs(rel) and rel or util.join(resolved.sdk_root, rel)
                    if fs.isdir(srcLib) and not is_bare_system_dir(srcLib) then
                        local dstName = (idx == 1) and "lib" or ("lib_" .. tostring(idx))
                        local dstLib = util.join(prefix, dstName)
                        if not fs.exists(dstLib) then
                            fs.symlink(srcLib, dstLib, { allow_external_target = true })
                        end
                        libdirs[#libdirs + 1] = dstLib
                        liveness[#liveness + 1] = srcLib
                    end
                end
            end

            local hasBins = next(binMap) ~= nil
            return {
                scope = "system",
                portable = false,
                actual_version = resolved.actual_version,
                external_origin = resolved.origin,
                executable_digest = resolved.primary_digest,
                binding_digests = resolved.digests,
                bin_map = binMap,
                binaries = hasBins and { binDir } or {},
                includes = util.uniq(includes),
                libdirs = util.uniq(libdirs),
                libs = util.deepcopy(spec.libs or {}),
                defines = util.deepcopy(spec.defines or {}),
                liveness_paths = util.uniq(liveness),
                sdk_root = resolved.sdk_root,
                host_provenance = {
                    channel = "plugins/channels/external",
                    ownership = "referenced",
                    requested_packages = {},
                    referenced_packages = {},
                    installed_packages = {},
                    transitive_installed = {},
                    host_paths_never_delete = true,
                },
            }
        end

        -- Read-only Phase B binding probe (zero prefix writes; feeds BindingHash in `port.lua`).
        local function probe_binding(ctx, spec)
            local resolved = resolve_candidates(ctx, spec, false)
            if not resolved.installed then
                return { installed = false }
            end
            return {
                installed = true,
                actual_version = resolved.actual_version,
                origin = resolved.origin,
                external_origin = resolved.origin,
                executable_digest = resolved.primary_digest,
                digests = resolved.digests,
                binding_digests = resolved.digests,
            }
        end

        -- Boundary #79: Host-level serial lock (`$GCPKG_HOME/locks/host-channel-<mgr>.lock`, AC-060)
        -- Falls back to `<cache_dir>/.locks/` only if `$GCPKG_HOME` is not explicitly configured/writable.
        local function resolve_host_home(ctx)
            if type(ctx) == "table" and type(ctx.home) == "string" and ctx.home ~= "" then
                return ctx.home
            end
            local explicitEnv = safe_getenv("GCPKG_HOME")
            if explicitEnv and explicitEnv ~= "" then return explicitEnv end
            return nil
        end

        local function host_fs(ctx)
            if type(ctx) == "table" and ctx.scope and type(ctx.scope.fs) == "function" then
                return ctx.scope:fs()
            end
            return fs
        end

        local function with_host_lock(ctx, mgrName, fn)
            local hfs = host_fs(ctx)
            local lockName = "host-channel-" .. tostring(mgrName or "os") .. ".lock"
            local hostHome = resolve_host_home(ctx)
            local candidates = {}
            if hostHome and hostHome ~= "" then
                candidates[#candidates + 1] = util.join(hostHome, "locks", lockName)
            end
            if type(ctx) == "table" and type(ctx.cache_dir) == "string" and ctx.cache_dir ~= "" then
                candidates[#candidates + 1] = util.join(ctx.cache_dir, ".locks", lockName)
            end
            if type(hfs.with_lock) == "function" then
                for _, lp in ipairs(candidates) do
                    local okDir = pcall(hfs.mkdirs, util.dirname(lp))
                    if okDir then
                        return hfs.with_lock(lp, fn, { exclusive = true, blocking = true })
                    end
                end
            end
            return fn()
        end

        -- Boundary #79 Gate 3b: Cross-Store conservative host-package reference ledger
        -- (`$GCPKG_HOME/host-pkg-refs.json`, AC-063).
        local function ledger_path(ctx)
            local h = resolve_host_home(ctx)
            if not h or h == "" then return nil end
            return util.join(h, "host-pkg-refs.json")
        end

        local function read_host_ledger(ctx)
            local hfs = host_fs(ctx)
            local lp = ledger_path(ctx)
            if not lp or not hfs.isfile(lp) then return {} end
            local ok, doc = pcall(json.decode, hfs.read(lp) or "")
            return (ok and type(doc) == "table") and doc or {}
        end

        local function write_host_ledger(ctx, doc)
            local hfs = host_fs(ctx)
            local lp = ledger_path(ctx)
            if not lp then return false end
            local ok = pcall(function()
                hfs.mkdirs(util.dirname(lp))
                hfs.write(lp, json.encode(doc, true) .. "\n")
            end)
            return ok
        end

        local function record_host_refs(ctx, channelId, pkgs)
            local storeRoot = (type(ctx) == "table" and (ctx.store_root or (ctx.store and ctx.store.root))) or nil
            if not storeRoot or storeRoot == "" then return end
            with_host_lock(ctx, "ledger", function()
                local doc = read_host_ledger(ctx)
                for _, pkg in ipairs(pkgs or {}) do
                    local rk = tostring(channelId) .. "::" .. tostring(pkg)
                    if type(doc[rk]) ~= "table" then doc[rk] = {} end
                    doc[rk][storeRoot] = { updated_at = os.time() }
                end
                write_host_ledger(ctx, doc)
            end)
        end

        -- Returns `(blocked: bool, reason: string|nil)` — strictly CONSERVATIVE KEEP if any other
        -- registered Store is inaccessible or still holds a manifest referencing `channelId::pkg`!
        local function check_cross_store_refs(ctx, channelId, pkg)
            local hfs = host_fs(ctx)
            local curStore = (type(ctx) == "table" and (ctx.store_root or (ctx.store and ctx.store.root))) or ""
            local doc = read_host_ledger(ctx)
            local rk = tostring(channelId) .. "::" .. tostring(pkg)
            local stores = doc[rk]
            if type(stores) ~= "table" then return false, nil end
            for otherStore, _ in pairs(stores) do
                if tostring(otherStore) ~= tostring(curStore) then
                    if not hfs.isdir(otherStore) then
                        return true, "cross-store ledger references inaccessible Store '" .. tostring(otherStore) .. "' (conservative KEEP)"
                    end
                    local manDir = util.join(otherStore, "manifest")
                    if not hfs.isdir(manDir) then
                        return true, "cross-store ledger Store '" .. tostring(otherStore) .. "' manifest dir inaccessible (conservative KEEP)"
                    end
                    local okList, entries = pcall(hfs.listdir, manDir)
                    if not okList or type(entries) ~= "table" then
                        return true, "cannot inspect manifests of Store '" .. tostring(otherStore) .. "' (conservative KEEP)"
                    end
                    for _, fn in ipairs(entries) do
                        if util.endswith(fn, ".json") then
                            local okR, raw = pcall(hfs.read, util.join(manDir, fn))
                            if not okR or type(raw) ~= "string" then
                                return true, "cannot read manifest '" .. tostring(fn) .. "' of other Store '" .. tostring(otherStore) .. "' (conservative KEEP)"
                            end
                            local okJ, m = pcall(json.decode, raw)
                            if okJ and type(m) == "table" and type(m.host_provenance) == "table"
                               and tostring(m.host_provenance.channel or "") == tostring(channelId) then
                                local hp = m.host_provenance
                                for _, field in ipairs({ "installed_packages", "referenced_packages", "transitive_installed", "requested_packages" }) do
                                    local list = hp[field]
                                    if type(list) == "table" and util.contains(list, pkg) then
                                        return true, "still referenced by other Store '" .. tostring(otherStore) .. "' manifest " .. tostring(m.key or fn)
                                    end
                                end
                            end
                        end
                    end
                end
            end
            return false, nil
        end

        local function prune_host_ref(ctx, channelId, pkg)
            local curStore = (type(ctx) == "table" and (ctx.store_root or (ctx.store and ctx.store.root))) or nil
            if not curStore or curStore == "" then return end
            with_host_lock(ctx, "ledger", function()
                local doc = read_host_ledger(ctx)
                local rk = tostring(channelId) .. "::" .. tostring(pkg)
                if type(doc[rk]) == "table" then
                    doc[rk][curStore] = nil
                    if next(doc[rk]) == nil then doc[rk] = nil end
                    write_host_ledger(ctx, doc)
                end
            end)
        end

        -- Boundary #79 Gate 4: Entity continuity check (version drift invalidates gcpkg ownership!).
        local function check_entity_continuity(pkg, currentRawVer, prov)
            if type(prov) ~= "table" then return true, nil end
            if type(prov.installed_versions) == "table" and prov.installed_versions[pkg] ~= nil then
                local origVer = tostring(prov.installed_versions[pkg])
                if origVer ~= "" and tostring(currentRawVer or "") ~= "" and tostring(currentRawVer) ~= origVer then
                    return false, "host package entity continuity broken: version changed externally (" .. origVer .. " -> " .. tostring(currentRawVer) .. "); ownership invalidated"
                end
            end
            return true, nil
        end

        -- Shared `sys-ports/sudo-cli` wrapper for Linux/BSD OS channels (AC-065).
        local function wrap_sudo(callerScope, cmd)
            if callerScope and type(callerScope.dep) == "function" then
                local okSudo, sudoDep = pcall(callerScope.dep, callerScope, "sys-ports/sudo-cli")
                if okSudo and sudoDep and sudoDep.bin_map and sudoDep.bin_map.sudo then
                    table.insert(cmd, 1, "-n")
                    table.insert(cmd, 1, sudoDep.bin_map.sudo)
                end
            end
            return cmd
        end

        -- Boundary #79: Exact before/after host package provenance snapshot ledger.
        local function build_host_provenance(channelId, requestedPkgs, beforeSet, afterSet, prevProv, opts)
            opts = opts or {}
            beforeSet = type(beforeSet) == "table" and beforeSet or {}
            afterSet = type(afterSet) == "table" and afterSet or {}
            local reqList = {}
            local reqSet = {}
            for _, p in ipairs(requestedPkgs or {}) do
                local s = util.trim(tostring(p or ""))
                if s ~= "" and not reqSet[s] then
                    reqSet[s] = true
                    reqList[#reqList + 1] = s
                end
            end

            local refSet = {}
            local prevInstSet = {}
            local prevTransSet = {}
            if type(prevProv) == "table" then
                for _, p in ipairs(prevProv.referenced_packages or {}) do
                    refSet[tostring(p)] = true
                end
                for _, p in ipairs(prevProv.installed_packages or {}) do
                    if (next(afterSet) == nil or afterSet[tostring(p)]) and not refSet[tostring(p)] then
                        prevInstSet[tostring(p)] = true
                    end
                end
                for _, p in ipairs(prevProv.transitive_installed or {}) do
                    if (next(afterSet) == nil or afterSet[tostring(p)]) and not refSet[tostring(p)] then
                        prevTransSet[tostring(p)] = true
                    end
                end
            end
            for _, p in ipairs(opts.projected_dep_pkgs or {}) do
                local s = tostring(p)
                if beforeSet[s] then refSet[s] = true end
            end

            local deltaSet = {}
            for pkg in pairs(afterSet) do
                if not beforeSet[pkg] then
                    deltaSet[pkg] = true
                end
            end

            local installedList, referencedList, transitiveList = {}, {}, {}
            local seenInst, seenRef, seenTrans = {}, {}, {}
            for _, pkg in ipairs(reqList) do
                if beforeSet[pkg] or refSet[pkg] then
                    if not seenRef[pkg] then seenRef[pkg] = true; referencedList[#referencedList + 1] = pkg end
                elseif deltaSet[pkg] or prevInstSet[pkg] then
                    if not seenInst[pkg] then seenInst[pkg] = true; installedList[#installedList + 1] = pkg end
                elseif afterSet[pkg] then
                    if not seenRef[pkg] then seenRef[pkg] = true; referencedList[#referencedList + 1] = pkg end
                end
            end
            for pkg in pairs(refSet) do
                if not seenRef[pkg] then seenRef[pkg] = true; referencedList[#referencedList + 1] = pkg end
            end
            for pkg in pairs(prevInstSet) do
                if not seenInst[pkg] and not seenRef[pkg] then
                    seenInst[pkg] = true; installedList[#installedList + 1] = pkg
                end
            end
            for pkg in pairs(prevTransSet) do
                if not seenInst[pkg] and not seenRef[pkg] and not seenTrans[pkg] then
                    seenTrans[pkg] = true; transitiveList[#transitiveList + 1] = pkg
                end
            end
            for pkg in pairs(deltaSet) do
                if not seenInst[pkg] and not seenRef[pkg] and not seenTrans[pkg] then
                    seenTrans[pkg] = true; transitiveList[#transitiveList + 1] = pkg
                end
            end
            table.sort(installedList)
            table.sort(referencedList)
            table.sort(transitiveList)

            local ownership
            if #installedList > 0 and #referencedList == 0 then
                ownership = "installed_by_gcpkg"
            elseif #installedList == 0 and #transitiveList == 0 then
                ownership = "referenced"
            else
                ownership = "partial"
            end

            return {
                channel = tostring(channelId),
                ownership = ownership,
                requested_packages = reqList,
                referenced_packages = referencedList,
                installed_packages = installedList,
                transitive_installed = transitiveList,
                installed_versions = type(opts.installed_versions) == "table" and util.deepcopy(opts.installed_versions) or nil,
                db_fingerprint = opts.db_fingerprint and tostring(opts.db_fingerprint) or nil,
                snapshot_before_at = tonumber(opts.snapshot_before_at) or os.time(),
                host_paths_never_delete = true,
            }
        end

        -- Package-Scoped Shadow Projection (Boundary #43).
        local function project_package_files(ctx, ownedFiles, opts)
            opts = opts or {}
            local prefix = ctx.prefix
            local incRoot = util.join(prefix, "include")
            local libRoot = util.join(prefix, "lib")
            local binRoot = util.join(prefix, "bin")
            local pcRoot = util.join(libRoot, "pkgconfig")
            local binMap = {}
            local libs = {}
            local liveness = {}
            local digests = {}
            local primaryDigest = nil
            local hasInc, hasLib, hasBin = false, false, false

            local function project_link(srcPath, dstPath)
                if not fs.exists(srcPath) then return end
                fs.mkdirs(util.dirname(dstPath))
                if not fs.exists(dstPath) then
                    fs.symlink(srcPath, dstPath, { allow_external_target = true })
                end
                liveness[#liveness + 1] = srcPath
            end

            local function record_digest(key, path)
                local okD, d = pcall(fs.sha256_file, path)
                if okD and type(d) == "string" and d ~= "" then
                    digests[key] = d
                    if not primaryDigest then primaryDigest = d end
                end
            end

            for _, rawPath in ipairs(ownedFiles or {}) do
                local p = util.trim(tostring(rawPath or ""))
                local pNorm = p:gsub("\\", "/")
                if p ~= "" and fs.isfile(p) then
                    local incRel = pNorm:match("/include/(.+)$")
                    if incRel then
                        -- Strip multiarch subdir (`x86_64-linux-gnu/...`, `aarch64-linux-musl/...`, `arm-linux-gnueabihf/...`)
                        local flatRel = incRel:gsub("^[%w_]+%-linux%-[%w_]+/", "")
                        project_link(p, util.join(incRoot, flatRel))
                        if flatRel ~= incRel then
                            project_link(p, util.join(incRoot, incRel))
                        end
                        hasInc = true
                    elseif pNorm:match("/pkgconfig/([^/]+%.pc)$") then
                        local pcName = pNorm:match("/pkgconfig/([^/]+%.pc)$")
                        local txt = fs.read(p) or ""
                        local rewritten = ("\n" .. txt)
                            :gsub("\n(prefix%s*=)[^\r\n]+", "\n%1${pcfiledir}/../..")
                            :gsub("\n(exec_prefix%s*=)[^\r\n]+", "\n%1${prefix}")
                            :gsub("\n(libdir%s*=)[^\r\n]+", "\n%1${exec_prefix}/lib")
                            :gsub("\n(includedir%s*=)[^\r\n]+", "\n%1${prefix}/include")
                            :sub(2)
                        fs.mkdirs(pcRoot)
                        fs.write(util.join(pcRoot, pcName), rewritten)
                        hasLib = true
                        liveness[#liveness + 1] = p
                    elseif pNorm:match("/lib[^/]*/.+%.so[%d%.]*$") or pNorm:match("/lib[^/]*/.+%.a$")
                           or pNorm:match("/lib[^/]*/.+%.dylib$") or pNorm:match("/lib[^/]*/.+%.lib$") then
                        local base = util.basename(p)
                        local realTarget = fs.realpath(p) or p
                        project_link(realTarget, util.join(libRoot, base))
                        if realTarget ~= p and fs.isfile(realTarget) then
                            local realBase = util.basename(realTarget)
                            if realBase ~= base then
                                project_link(realTarget, util.join(libRoot, realBase))
                            end
                            local sonameBase = realBase:match("^(lib[^/]+%.so%.%d+)")
                            if sonameBase and sonameBase ~= base and sonameBase ~= realBase then
                                project_link(realTarget, util.join(libRoot, sonameBase))
                            end
                        end
                        local libStem = base:match("^lib(.+)%.so$") or base:match("^lib(.+)%.a$")
                                        or base:match("^lib(.+)%.dylib$") or base:match("^(.+)%.lib$")
                        if libStem then libs[#libs + 1] = libStem end
                        record_digest("lib:" .. base, realTarget)
                        hasLib = true
                    elseif pNorm:match("/bin/([^/]+)$") or pNorm:match("/sbin/([^/]+)$")
                           or ((isWin or opts.project_root_exes) and pNorm:lower():match("%.exe$")) then
                        local bName = util.basename(p)
                        local dirReal = fs.realpath(util.dirname(p)) or util.dirname(p)
                        local preserved = util.join(dirReal, bName)
                        write_thin_wrapper(binRoot, bName, preserved)
                        binMap[bName] = preserved
                        liveness[#liveness + 1] = preserved
                        record_digest("bin:" .. bName, preserved)
                        hasBin = true
                    end
                end
            end

            return {
                scope = "system",
                portable = false,
                includes = hasInc and { incRoot } or {},
                libdirs = hasLib and { libRoot } or {},
                binaries = hasBin and { binRoot } or {},
                bin_map = binMap,
                libs = util.uniq(libs),
                liveness_paths = util.uniq(liveness),
                executable_digest = primaryDigest,
                binding_digests = digests,
            }
        end

        local function declare(spec)
            spec = spec or {}
            local sdk = spec.sdk or spec
            return {
                build = function(ctx)
                    local envList = {}
                    if type(sdk.env) == "string" then envList[#envList + 1] = sdk.env
                    elseif type(sdk.env) == "table" then
                        for _, e in ipairs(sdk.env) do envList[#envList + 1] = e end
                    end
                    for _, e in ipairs(sdk.alt_env or {}) do envList[#envList + 1] = e end
                    local roots = {}
                    if type(sdk.default) == "string" then roots[#roots + 1] = sdk.default
                    elseif type(sdk.default) == "function" then
                        local ok, r = pcall(sdk.default, ctx)
                        if ok and type(r) == "string" then roots[#roots + 1] = r end
                    end
                    local probe = {
                        env = envList,
                        root_candidates = roots,
                        binaries = type(sdk.binaries_list) == "table" and sdk.binaries_list or {},
                        optional_binaries = true,
                        includes = type(sdk.includes) == "table" and sdk.includes or {},
                        libdirs = type(sdk.libdirs) == "table" and sdk.libdirs or {},
                        libs = type(sdk.libs) == "table" and sdk.libs or {},
                    }
                    return bind_external(ctx, probe)
                end,
            }
        end

        -- Shared OS-channel skeleton helpers (pure generic callback orchestration; zero OS specifics).
        local function resolve_cli_tool(cli, nameOrCands, cliPortId)
            local cands = type(nameOrCands) == "table" and nameOrCands or { nameOrCands }
            local primary = tostring(cands[1] or "")
            if cli and type(cli.bin_map) == "table" then
                for _, n in ipairs(cands) do
                    local stem = tostring(n):gsub("%.exe$", ""):gsub("%.cmd$", "")
                    if cli.bin_map[n] then return cli.bin_map[n] end
                    if cli.bin_map[stem] then return cli.bin_map[stem] end
                end
            end
            if cli and cli.prefix then
                for _, n in ipairs(cands) do
                    local cand = util.join(cli.prefix, "bin", n)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: '" .. primary .. "' missing from installed " .. tostring(cliPortId or "cli port"))
        end

        local function make_liveness_check(providerId, label, queryFn, lopts)
            lopts = lopts or {}
            return function(m)
                if not (m and type(m.channel) == "table" and m.channel.provider == providerId) then return nil end
                local ok, rawVer = queryFn(m.channel.package)
                if not ok then
                    return { ok = false, reason = label .. " '" .. tostring(m.channel.package) .. "' was removed from host" }
                end
                if m.channel.raw_version
                   and (not lopts.ignore_ver or m.channel.raw_version ~= lopts.ignore_ver)
                   and rawVer ~= m.channel.raw_version then
                    return {
                        ok = false,
                        reason = label .. " '" .. tostring(m.channel.package) .. "' version drifted ("
                                 .. tostring(m.channel.raw_version) .. " -> " .. tostring(rawVer) .. ")",
                    }
                end
                return { ok = true }
            end
        end

        local function make_probe_binding(specKey, originPrefix, queryFn, popts)
            popts = popts or {}
            return function(_, pkgSpec)
                local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec[specKey]) or tostring(pkgSpec or "")
                if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
                local ok, rawVer, extra = queryFn(pkg)
                if not ok then return { installed = false } end
                local normVer = popts.normalize_ver and popts.normalize_ver(rawVer) or rawVer
                local actual = (normVer and normVer ~= "") and normVer or rawVer
                local origin = popts.format_origin and popts.format_origin(pkg, rawVer, extra)
                    or (originPrefix .. ":" .. pkg .. "=" .. tostring(rawVer))
                return { installed = true, actual_version = actual, origin = origin }
            end
        end

        local function run_os_pkg_install(ctx, pkgSpec, opts, spec)
            opts = opts or {}
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec[spec.spec_key]) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then
                error("channels/" .. spec.lock_name .. ": invalid package name: " .. tostring(pkg))
            end
            local pkgKey = spec.lowercase_key and pkg:lower() or pkg
            local snapAt = os.time()
            local installed, rawVer, extra = spec.query(pkg)
            local beforeSet, afterSet
            if not installed then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: " .. spec.label .. " '" .. pkg .. "' not installed; pass --allow-host-install")
                end
                with_host_lock(ctx, spec.lock_name, function()
                    installed, rawVer, extra = spec.query(pkg)
                    if installed then
                        beforeSet = { [pkgKey] = true }; afterSet = { [pkgKey] = true }; return
                    end
                    beforeSet = spec.snapshot and spec.snapshot() or {}
                    local rc = spec.install_exec(pkg, ctx)
                    if rc ~= 0 then
                        local prefix = spec.install_err_prefix or "E_PRIVILEGE_REQUIRED: "
                        error(prefix .. spec.lock_name .. " install failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                    end
                    installed, rawVer, extra = spec.query(pkg)
                    if not installed then
                        error("channels/" .. spec.lock_name .. ": package '" .. pkg .. "' missing after install")
                    end
                    afterSet = spec.snapshot and spec.snapshot() or { [pkgKey] = true }
                end)
            else
                beforeSet = { [pkgKey] = true }
                afterSet = { [pkgKey] = true }
            end

            local normVer = spec.normalize_ver and spec.normalize_ver(rawVer) or rawVer
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer and normVer ~= ""
               and (not spec.ignore_ver or normVer ~= spec.ignore_ver)
               and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: " .. spec.label .. " '" .. pkg .. "' version "
                      .. tostring(normVer) .. " violates " .. tostring(verRange))
            end

            local projected
            if spec.project then
                projected = spec.project(ctx, pkg, rawVer, normVer, extra, opts)
            else
                projected = { scope = "system", portable = false, includes = {}, libdirs = {}, binaries = {}, libs = {} }
            end
            projected.actual_version = (normVer and normVer ~= "") and normVer or rawVer
            projected.external_origin = spec.format_origin and spec.format_origin(pkg, rawVer, extra)
                or (spec.lock_name .. ":" .. pkg .. "=" .. tostring(rawVer))
            local chanRec = { provider = spec.provider, package = pkg, raw_version = rawVer }
            if spec.extra_channel_fields then
                for k, v in pairs(spec.extra_channel_fields(pkg, rawVer, extra) or {}) do chanRec[k] = v end
            end
            projected.channel = chanRec
            projected.system_effects = { spec.lock_name .. ":" .. pkg }
            projected.host_provenance = build_host_provenance(
                spec.provider, { pkgKey }, beforeSet, afterSet,
                ctx and ctx.prev_host_provenance,
                { snapshot_before_at = snapAt, installed_versions = { [pkgKey] = rawVer } }
            )
            record_host_refs(ctx, spec.provider, { pkgKey })
            return projected
        end

        local function run_os_pkg_uninstall(ctx, pkgNames, opts, spec)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            with_host_lock(ctx, spec.lock_name, function()
                for _, rawPkg in ipairs(pkgNames or {}) do
                    local pkg = util.trim(tostring(rawPkg or ""))
                    if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                        local pkgKey = spec.lowercase_key and pkg:lower() or pkg
                        local okInst, curVer, extra = spec.query(pkg)
                        if not okInst then
                            kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                        else
                            local protReason = spec.is_protected and spec.is_protected(pkg, pkgKey, extra) or nil
                            if protReason then
                                kept[#kept + 1] = { package = pkg, reason = protReason }
                            else
                                local crossBlocked, crossReason = check_cross_store_refs(ctx, spec.provider, pkgKey)
                                local provEntry = opts.provenance_by_pkg and (opts.provenance_by_pkg[pkg] or opts.provenance_by_pkg[pkgKey])
                                local contOk, contReason = check_entity_continuity(pkgKey, curVer, provEntry)
                                if crossBlocked then
                                    kept[#kept + 1] = { package = pkg, reason = crossReason }
                                elseif not contOk then
                                    kept[#kept + 1] = { package = pkg, reason = contReason }
                                else
                                    local canRem, whyKeep = spec.pre_remove_check(pkg, pkgKey, curVer, extra, opts)
                                    if not canRem then
                                        kept[#kept + 1] = { package = pkg, reason = whyKeep or "refused removal (conservative KEEP)" }
                                    elseif opts.dry_run then
                                        willRemove[#willRemove + 1] = pkg
                                    else
                                        local rc = spec.remove_exec(pkg)
                                        if rc == 0 then
                                            removed[#removed + 1] = pkg
                                            prune_host_ref(ctx, spec.provider, pkgKey)
                                        elseif opts.strict_purge_host then
                                            error("E_PRIVILEGE_REQUIRED: " .. spec.remove_label .. " failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                        else
                                            kept[#kept + 1] = { package = pkg, reason = spec.remove_label .. " failed (exit " .. tostring(rc) .. ")" }
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end)
            return { will_remove = willRemove, removed = removed, kept = kept }
        end

        -- Shared RPM query/snapshot/reverse-dependency helpers for RPM-backed OS channels (dnf, zypper).
        local function make_rpm_helpers(callerScope, toolFn, channelLabel)
            local function query_installed(pkg)
                local out, code = callerScope:capture({ toolFn("rpm"), "-q", "--qf", "%{VERSION}\n", "--", pkg }, { clean_env = true })
                if code ~= 0 or not out then return false, nil end
                local first = util.lines(out)[1] or ""
                return first ~= "", util.trim(first)
            end
            local function snapshot_installed()
                local out, code = callerScope:capture({ toolFn("rpm"), "-qa", "--qf", "%{NAME}\n" }, { clean_env = true })
                if code ~= 0 or not out then
                    error("E_CHANNEL_SNAPSHOT_FAILED: rpm -qa failed (exit " .. tostring(code) .. ")")
                end
                local set = {}
                for _, line in ipairs(util.lines(out)) do
                    local n = util.trim(line)
                    if n ~= "" then set[n] = true end
                end
                return set
            end
            local function project_files(c, pkg, _, _, _, o)
                local filesOut, fCode = callerScope:capture({ toolFn("rpm"), "-ql", "--", pkg }, { clean_env = true })
                if fCode ~= 0 then error("channels/" .. tostring(channelLabel) .. ": rpm -ql failed for '" .. pkg .. "'") end
                return project_package_files(c, util.lines(filesOut or ""), o)
            end
            local function check_rdeps(pkg)
                local rdeps, seenR, queryFailed = {}, {}, false
                local function check_cap(cap)
                    local reqOut, reqCode = callerScope:capture({ toolFn("rpm"), "-q", "--qf", "%{NAME}\n", "--whatrequires", "--", cap }, {
                        env = { LC_ALL = "C" }, clean_env = true,
                    })
                    if reqCode == 0 and reqOut then
                        for _, line in ipairs(util.lines(reqOut)) do
                            local r = util.trim(line)
                            if r ~= "" and r ~= pkg and not seenR[r] then
                                seenR[r] = true; rdeps[#rdeps + 1] = r
                            end
                        end
                    elseif not (reqOut and tostring(reqOut):find("no package requires", 1, true)) then
                        queryFailed = true
                    end
                end
                check_cap(pkg)
                local provOut, provCode = callerScope:capture({ toolFn("rpm"), "-q", "--provides", "--", pkg }, {
                    env = { LC_ALL = "C" }, clean_env = true,
                })
                if provCode ~= 0 or not provOut then
                    queryFailed = true
                else
                    for _, line in ipairs(util.lines(provOut)) do
                        local cap = util.trim(line):match("^([^%s=<>]+)")
                        if cap and cap ~= "" and cap ~= pkg then check_cap(cap) end
                    end
                end
                if queryFailed then return false, "rpm reverse-dependency query failed (fail-closed conservative KEEP)" end
                if #rdeps > 0 then return false, "still required by host RPM(s): " .. table.concat(rdeps, ", ") end
                return true
            end
            return {
                query = query_installed,
                snapshot = snapshot_installed,
                project = project_files,
                check_rdeps = check_rdeps,
            }
        end

        local api = {
            name = "external",
            is_bare_system_dir = is_bare_system_dir,
            write_thin_wrapper = write_thin_wrapper,
            find_binary = find_binary,
            bind_external = bind_external,
            probe_binding = probe_binding,
            with_host_lock = with_host_lock,
            record_host_refs = record_host_refs,
            check_cross_store_refs = check_cross_store_refs,
            prune_host_ref = prune_host_ref,
            check_entity_continuity = check_entity_continuity,
            wrap_sudo = wrap_sudo,
            build_host_provenance = build_host_provenance,
            project_package_files = project_package_files,
            resolve_cli_tool = resolve_cli_tool,
            make_liveness_check = make_liveness_check,
            make_probe_binding = make_probe_binding,
            run_os_pkg_install = run_os_pkg_install,
            run_os_pkg_uninstall = run_os_pkg_uninstall,
            make_rpm_helpers = make_rpm_helpers,
            declare = declare,
        }
        return {
            api = api,
            services = {
                channel = { external = { name = "external", impl = api, priority = 10 } },
            },
            modules = {
                ["gcpkg.build.external"] = api,
            },
        }
    end,
}
