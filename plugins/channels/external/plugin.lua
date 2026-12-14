-- External Host Binary/SDK Binder & Package-Scoped Shadow Projector (Boundaries #2, #12, #43, #44).
-- Architectural iron laws:
--   1. NEVER exports bare `/usr/bin`, `/bin`, `/usr/include`, or `/usr/lib`!
--   2. For every explicitly declared binary, creates an isolated thin wrapper inside
--      `<ctx.prefix>/bin/<name>` (`exec '/abs/real/path' "$@"`) that preserves real
--      `argv[0]` (so Clang locates `../lib/clang/N`), plus records `bin_map[name] = absPath`.
--   3. For package-scoped OS channels (`apt`/`dnf`/`pacman`/`apk`/`brew`), projects ONLY
--      files owned by that exact package (following split `-dev` `.so` symlinks into their
--      runtime library targets) into `<ctx.prefix>/{include,lib,bin}` and rewrites `.pc`
--      `prefix=` to `${pcfiledir}/../..`.
local util = require("gcpkg.util")
local version = require("gcpkg.version")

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
                local cmdPath = util.join(dstBinDir, name:gsub("%.cmd$", "") .. ".cmd")
                fs.write(cmdPath, "@echo off\r\n\"" .. realAbsPath:gsub("/", "\\") .. "\" %*\r\n")
                return cmdPath
            else
                local shPath = util.join(dstBinDir, name)
                fs.write(shPath, "#!/bin/sh\nexec " .. shquote(realAbsPath) .. " \"$@\"\n")
                pcall(fs.chmod, shPath, 493) -- 0755
                return shPath
            end
        end

        local function find_all_binaries(name, extraDirs, strictOnly)
            local exts = isWin and { "", ".exe", ".cmd", ".bat" } or { "" }
            local searchDirs = {}
            for _, d in ipairs(extraDirs or {}) do
                if type(d) == "string" and d ~= "" then searchDirs[#searchDirs + 1] = d end
            end
            if not strictOnly then
                local hostPath = safe_getenv("PATH") or ""
                for _, d in ipairs(util.split_path_list(hostPath)) do
                    searchDirs[#searchDirs + 1] = d
                end
                if not isWin then
                    for _, d in ipairs({ "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin" }) do
                        searchDirs[#searchDirs + 1] = d
                    end
                end
            end
            local found, seenReal = {}, {}
            for _, dir in ipairs(util.uniq(searchDirs)) do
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
            local all = find_all_binaries(name, extraDirs, strictOnly)
            return all[1]
        end

        local function probe_bin_version(binPath, spec)
            if type(spec.version_cmd) ~= "table" or #spec.version_cmd == 0 then return nil end
            local cmd = util.deepcopy(spec.version_cmd)
            cmd[1] = binPath
            local out, code = scope:capture(cmd, { clean_env = true })
            if code == 0 and out then
                local pat = spec.version_pattern or "(%d+%.%d+[%.%d]*)"
                return tostring(out):match(pat)
            end
            return nil
        end

        -- Read-only Stage-0 host binary/SDK binding with multi-instance external coexistence
        -- (`ctx.ext_opts.ext_root`, `ctx.ext_opts.ext_bin`, multi-candidate version matching).
        local function bind_external(ctx, spec)
            spec = spec or {}
            local extOpts = (type(ctx.ext_opts) == "table") and ctx.ext_opts or {}
            local verReqs = (type(ctx.version_reqs) == "table") and ctx.version_reqs or {}
            local prefix = ctx.prefix
            local binDir = util.join(prefix, "bin")
            local binMap = {}
            local liveness = {}
            local searchDirs = {}
            local strictSearch = false

            -- Resolve optional SDK root (`ext_root` override takes strict priority with zero fallback!)
            local sdkRoot = nil
            if type(extOpts.ext_root) == "string" and extOpts.ext_root ~= "" then
                if not fs.isdir(extOpts.ext_root) then
                    error("E_EXTERNAL_TOOL_MISSING: explicit ext_root directory does not exist: " .. extOpts.ext_root)
                end
                sdkRoot = fs.realpath(extOpts.ext_root) or extOpts.ext_root
                strictSearch = true
            end
            if not sdkRoot and spec.env then
                local envList = type(spec.env) == "table" and spec.env or { spec.env }
                for _, e in ipairs(envList) do
                    local v = safe_getenv(e)
                    if v and fs.isdir(v) then sdkRoot = v; break end
                end
            end
            if not sdkRoot and type(spec.root_candidates) == "table" then
                for _, cand in ipairs(spec.root_candidates) do
                    if fs.isdir(cand) then sdkRoot = cand; break end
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

            -- Pick best candidate for `bName`: honors explicit `ext_bin` (primary binary gets
            -- `ext_bin` directly; sibling binaries in multi-binary specs resolve in `dirname(ext_bin)`
            -- first so e.g. `clang` + `clang++` or `tar` + `gzip` never collapse to the same file!),
            -- else scans ALL host candidates when `verReqs` is non-empty!
            local function pick_binary(bName, isPrimary)
                if type(extOpts.ext_bin) == "string" and extOpts.ext_bin ~= "" then
                    if not fs.isfile(extOpts.ext_bin) then
                        error("E_EXTERNAL_TOOL_MISSING: explicit ext_bin does not exist: " .. extOpts.ext_bin)
                    end
                    local extBase = util.basename(extOpts.ext_bin):gsub("%.exe$", ""):gsub("%.cmd$", "")
                    local dirReal = fs.realpath(util.dirname(extOpts.ext_bin)) or util.dirname(extOpts.ext_bin)
                    if isPrimary or extBase == bName then
                        return util.join(dirReal, util.basename(extOpts.ext_bin))
                    end
                    local sib = find_all_binaries(bName, { dirReal }, true)
                    if #sib > 0 then return sib[1] end
                end
                local cands = find_all_binaries(bName, searchDirs, strictSearch)
                if #cands == 0 then return nil end
                if #verReqs == 0 or type(spec.version_cmd) ~= "table" or #spec.version_cmd == 0 then
                    return cands[1]
                end
                local bestPath, bestVer = nil, nil
                local seenSummary = {}
                for _, cp in ipairs(cands) do
                    local pv = probe_bin_version(cp, spec)
                    seenSummary[#seenSummary + 1] = cp .. "=" .. tostring(pv or "?")
                    if pv and version.satisfies_all(pv, verReqs) then
                        if not bestVer or version.compare(pv, bestVer) > 0 then
                            bestPath, bestVer = cp, pv
                        end
                    end
                end
                if bestPath then return bestPath, bestVer end
                return nil, nil, seenSummary
            end

            -- 1. Project ONLY explicitly declared binaries as thin wrappers (NEVER export /usr/bin!)
            local missingBins = {}
            local mismatchedDesc = {}
            local probedBestVer = nil
            for idx, bName in ipairs(spec.binaries or {}) do
                local realPath, pv, seen = pick_binary(bName, idx == 1)
                if realPath then
                    write_thin_wrapper(binDir, bName, realPath)
                    binMap[bName] = realPath
                    liveness[#liveness + 1] = realPath
                    if pv and not probedBestVer then probedBestVer = pv end
                else
                    missingBins[#missingBins + 1] = bName
                    if seen and #seen > 0 then
                        for _, s in ipairs(seen) do mismatchedDesc[#mismatchedDesc + 1] = s end
                    end
                end
            end
            if #missingBins > 0 and spec.optional_binaries ~= true then
                if #mismatchedDesc > 0 then
                    error("E_CHANNEL_VERSION_MISMATCH: external '" .. tostring(ctx.port_id)
                          .. "' found host binaries [" .. table.concat(mismatchedDesc, ", ")
                          .. "] but none satisfied version constraints [" .. table.concat(verReqs, ", ") .. "]")
                end
                error("E_EXTERNAL_TOOL_MISSING: required external host binary not found: "
                      .. table.concat(missingBins, ", "))
            end
            if type(spec.any_of_binaries) == "table" and #spec.any_of_binaries > 0 then
                local foundAny = false
                for idx, bName in ipairs(spec.any_of_binaries) do
                    local realPath, pv, seen = pick_binary(bName, idx == 1 and not foundAny)
                    if realPath then
                        write_thin_wrapper(binDir, bName, realPath)
                        binMap[bName] = realPath
                        liveness[#liveness + 1] = realPath
                        if pv and not probedBestVer then probedBestVer = pv end
                        foundAny = true
                    elseif seen and #seen > 0 then
                        for _, s in ipairs(seen) do mismatchedDesc[#mismatchedDesc + 1] = s end
                    end
                end
                if not foundAny then
                    if #mismatchedDesc > 0 then
                        error("E_CHANNEL_VERSION_MISMATCH: external '" .. tostring(ctx.port_id)
                              .. "' found host binaries [" .. table.concat(mismatchedDesc, ", ")
                              .. "] but none satisfied version constraints [" .. table.concat(verReqs, ", ") .. "]")
                    end
                    error("E_EXTERNAL_TOOL_MISSING: none of the required external host binaries found: "
                          .. table.concat(spec.any_of_binaries, ", "))
                end
            end
            for _, bName in ipairs(spec.optional_binaries_list or {}) do
                local realPath = find_binary(bName, searchDirs, strictSearch)
                if realPath then
                    write_thin_wrapper(binDir, bName, realPath)
                    binMap[bName] = realPath
                    liveness[#liveness + 1] = realPath
                end
            end
            if spec.require_at_least_one == true and next(binMap) == nil then
                local expected = util.concat(spec.binaries or {}, spec.any_of_binaries or {}, spec.optional_binaries_list or {})
                error("E_EXTERNAL_TOOL_MISSING: no matching external host binary found (checked: "
                      .. table.concat(expected, ", ") .. ")")
            end

            -- 2. Project optional SDK include/lib subtrees into isolated prefix
            local includes, libdirs = {}, {}
            if sdkRoot then
                for _, rel in ipairs(spec.includes or {}) do
                    local srcInc = util.isabs(rel) and rel or util.join(sdkRoot, rel)
                    if fs.isdir(srcInc) then
                        local dstInc = util.join(prefix, "include")
                        if not fs.exists(dstInc) then
                            fs.symlink(srcInc, dstInc, { allow_external_target = true })
                        end
                        includes[#includes + 1] = dstInc
                        liveness[#liveness + 1] = srcInc
                    end
                end
                for _, rel in ipairs(spec.libdirs or {}) do
                    local srcLib = util.isabs(rel) and rel or util.join(sdkRoot, rel)
                    if fs.isdir(srcLib) then
                        local dstLib = util.join(prefix, "lib")
                        if not fs.exists(dstLib) then
                            fs.symlink(srcLib, dstLib, { allow_external_target = true })
                        end
                        libdirs[#libdirs + 1] = dstLib
                        liveness[#liveness + 1] = srcLib
                    end
                end
            end

            -- 3. Probe actual version if version_cmd provided (supports fallback to first found binary in binMap)
            local actualVer = probedBestVer or spec.version or ctx.version
            local probedVer = (probedBestVer ~= nil)
            if not probedVer and type(spec.version_cmd) == "table" and #spec.version_cmd > 0 then
                local cmd = util.deepcopy(spec.version_cmd)
                if binMap[cmd[1]] then
                    cmd[1] = binMap[cmd[1]]
                elseif cmd[1] == "@first" then
                    for _, k in ipairs(util.keys(binMap)) do cmd[1] = binMap[k]; break end
                end
                if util.isabs(cmd[1]) and fs.isfile(cmd[1]) then
                    local parsed = probe_bin_version(cmd[1], spec)
                    if parsed then actualVer = parsed; probedVer = true end
                end
            end
            local effRange = spec.version_range or (probedVer and ctx.doc and ctx.doc.version_range) or nil
            if effRange and actualVer then
                if not version.satisfies(actualVer, effRange) then
                    error("E_CHANNEL_VERSION_MISMATCH: external '" .. tostring(ctx.port_id)
                          .. "' has host version " .. tostring(actualVer)
                          .. " outside required range " .. tostring(effRange))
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
            local hasBins = next(binMap) ~= nil
            return {
                scope = "system",
                portable = false,
                actual_version = actualVer,
                external_origin = origin,
                executable_digest = primaryDigest,
                binding_digests = binDigests,
                bin_map = binMap,
                binaries = hasBins and { binDir } or {},
                includes = util.uniq(includes),
                libdirs = util.uniq(libdirs),
                libs = util.deepcopy(spec.libs or {}),
                defines = util.deepcopy(spec.defines or {}),
                liveness_paths = util.uniq(liveness),
                sdk_root = sdkRoot,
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
            spec = spec or {}
            local extOpts = (type(ctx and ctx.ext_opts) == "table") and ctx.ext_opts or {}
            local searchDirs = {}
            local strictSearch = false
            local sdkRoot = nil
            if type(extOpts.ext_root) == "string" and extOpts.ext_root ~= "" and fs.isdir(extOpts.ext_root) then
                sdkRoot = fs.realpath(extOpts.ext_root) or extOpts.ext_root
                strictSearch = true
                searchDirs[#searchDirs + 1] = util.join(sdkRoot, spec.bin_subdir or "bin")
                searchDirs[#searchDirs + 1] = sdkRoot
            elseif type(spec.search_dirs) == "table" then
                for _, d in ipairs(spec.search_dirs) do searchDirs[#searchDirs + 1] = d end
            end
            local primaryBin = nil
            if type(extOpts.ext_bin) == "string" and extOpts.ext_bin ~= "" and fs.isfile(extOpts.ext_bin) then
                local dirReal = fs.realpath(util.dirname(extOpts.ext_bin)) or util.dirname(extOpts.ext_bin)
                primaryBin = util.join(dirReal, util.basename(extOpts.ext_bin))
            else
                for _, list in ipairs({ spec.binaries or {}, spec.any_of_binaries or {} }) do
                    for _, bName in ipairs(list) do
                        local hit = find_binary(bName, searchDirs, strictSearch)
                        if hit then primaryBin = hit; break end
                    end
                    if primaryBin then break end
                end
            end
            if not primaryBin and not sdkRoot then
                return { installed = false }
            end
            local actualVer = primaryBin and probe_bin_version(primaryBin, spec) or spec.version or (ctx and ctx.version)
            local digests = {}
            if primaryBin then
                local okD, d = pcall(fs.sha256_file, primaryBin)
                if okD and d then digests[util.basename(primaryBin)] = d end
            end
            return {
                installed = true,
                actual_version = actualVer,
                origin = sdkRoot or primaryBin,
                digests = digests,
            }
        end

        -- Boundary #79: Exact before/after host package provenance snapshot ledger.
        -- Preserves historical `referenced_packages` across `--force` / `rebind` so a pre-existing
        -- host package can NEVER be promoted to `installed_by_gcpkg`!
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

            -- Preserve historical referenced packages (monotonic safety rule!)
            local refSet = {}
            local prevInstSet = {}
            if type(prevProv) == "table" then
                for _, p in ipairs(prevProv.referenced_packages or {}) do
                    refSet[tostring(p)] = true
                end
                for _, p in ipairs(prevProv.installed_packages or {}) do
                    if afterSet[tostring(p)] and not refSet[tostring(p)] then
                        prevInstSet[tostring(p)] = true
                    end
                end
            end

            local deltaSet = {}
            for pkg in pairs(afterSet) do
                if not beforeSet[pkg] then
                    deltaSet[pkg] = true
                end
            end

            local installedList, referencedList, transitiveList = {}, {}, {}
            local seenInst, seenRef = {}, {}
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
            for pkg in pairs(deltaSet) do
                if not seenInst[pkg] and not seenRef[pkg] then
                    transitiveList[#transitiveList + 1] = pkg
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
                snapshot_before_at = tonumber(opts.snapshot_before_at) or os.time(),
                host_paths_never_delete = true,
            }
        end

        -- Package-Scoped Shadow Projection (Boundary #43):
        -- Projects ONLY files owned by a specific OS package into `<ctx.prefix>/{include,lib,bin}`
        -- so downstream builds NEVER see unowned `/usr/include/*`, `/usr/lib/*`, or `/usr/bin/*`!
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
            local hasInc, hasLib, hasBin = false, false, false

            local function project_link(srcPath, dstPath)
                if not fs.exists(srcPath) then return end
                fs.mkdirs(util.dirname(dstPath))
                if not fs.exists(dstPath) then
                    fs.symlink(srcPath, dstPath, { allow_external_target = true })
                end
                liveness[#liveness + 1] = srcPath
            end

            for _, rawPath in ipairs(ownedFiles or {}) do
                local p = util.trim(tostring(rawPath or ""))
                local pNorm = p:gsub("\\", "/")
                if p ~= "" and fs.isfile(p) then
                    -- Headers: `/usr/include/...`, `/usr/local/include/...`, `/opt/homebrew/Cellar/.../include/...`
                    local incRel = pNorm:match("/include/(.+)$")
                    if incRel then
                        -- Strip Debian multiarch subdir (`x86_64-linux-gnu/...`) into standard include tree
                        local flatRel = incRel:gsub("^[%w_]+%-linux%-gnu/", "")
                        project_link(p, util.join(incRoot, flatRel))
                        if flatRel ~= incRel then
                            project_link(p, util.join(incRoot, incRel))
                        end
                        hasInc = true
                    elseif pNorm:match("/pkgconfig/([^/]+%.pc)$") then
                        local pcName = pNorm:match("/pkgconfig/([^/]+%.pc)$")
                        local txt = fs.read(p) or ""
                        -- Rewrite prefix=, exec_prefix=, libdir=, includedir= to relocatable `${pcfiledir}/../..`
                        local rewritten = ("\n" .. txt)
                            :gsub("\n(prefix=)[^\r\n]+", "\n%1${pcfiledir}/../..")
                            :gsub("\n(exec_prefix=)[^\r\n]+", "\n%1${prefix}")
                            :gsub("\n(libdir=)[^\r\n]+", "\n%1${exec_prefix}/lib")
                            :gsub("\n(includedir=)[^\r\n]+", "\n%1${prefix}/include")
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
                        -- Follow split `-dev` `.so` symlink -> runtime SONAME target (e.g. `zlib1g-dev` -> `zlib1g` `libz.so.1`)!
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
                        local libStem = base:match("^lib([^%.]+)%.so$") or base:match("^lib([^%.]+)%.a$")
                                        or base:match("^lib([^%.]+)%.dylib$") or base:match("^([^%.]+)%.lib$")
                        if libStem then libs[#libs + 1] = libStem end
                        hasLib = true
                    elseif pNorm:match("/bin/([^/]+)$") or pNorm:match("/sbin/([^/]+)$") then
                        local bName = util.basename(p)
                        local dirReal = fs.realpath(util.dirname(p)) or util.dirname(p)
                        local preserved = util.join(dirReal, bName)
                        write_thin_wrapper(binRoot, bName, preserved)
                        binMap[bName] = preserved
                        liveness[#liveness + 1] = preserved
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

        local api = {
            name = "external",
            write_thin_wrapper = write_thin_wrapper,
            find_binary = find_binary,
            bind_external = bind_external,
            probe_binding = probe_binding,
            build_host_provenance = build_host_provenance,
            project_package_files = project_package_files,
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
