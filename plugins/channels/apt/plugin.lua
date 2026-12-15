-- Debian/Ubuntu APT Channel Plugin (Boundaries #41-#45, #79).
-- 1. Strictly uses `dpkg-query` & `apt-get` from declared `sys-ports/apt-cli` (ZERO bare host PATH!).
-- 2. Idempotent check-first: if `dpkg-query -W` reports `install ok installed`, ZERO `apt-get install`,
--    ZERO root needed, 100% offline!
-- 3. Boundary #79: Exact before/after `dpkg-query` snapshot diff records `host_provenance`
--    (`ownership: referenced | installed_by_gcpkg | partial`) and provides safe `uninstall_host_pkgs`
--    with Essential/Priority + reverse-dependency checks!
-- 4. Projects ONLY files listed by `dpkg-query -L <pkg>` into `<ctx.prefix>`, NEVER exports bare `/usr/include`!
local util = require("gcpkg.util")
local version = require("gcpkg.version")
local yaml = require("gcpkg.yaml")

local function normalize_deb_version(raw)
    local v = util.trim(tostring(raw or ""))
    v = v:gsub("^%d+:", "")          -- strip Debian epoch (`1:1.3.1-1ubuntu2` -> `1.3.1-1ubuntu2`)
    v = v:gsub("%-.*$", "")          -- strip Debian revision
    v = v:gsub("%+.*$", ""):gsub("~.*$", "")
    return v
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local facts = {}
        if manifest and manifest.prefix then
            local rawF = fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml"))
            if rawF then facts = yaml.parse(rawF) or {} end
        end
        local ext = scope:use("plugins/channels/external")
        local aptCli = scope:dep("sys-ports/apt-cli")

        local function tool(name)
            if aptCli and type(aptCli.bin_map) == "table" and aptCli.bin_map[name] then
                return aptCli.bin_map[name]
            end
            if aptCli and aptCli.prefix then
                local cand = util.join(aptCli.prefix, "bin", name)
                if fs.isfile(cand) then return cand end
            end
            error("E_HOST_TOOL_FORBIDDEN: '" .. name .. "' missing from installed sys-ports/apt-cli")
        end

        local function query_installed(pkg)
            local out, code = scope:capture({
                tool("dpkg-query"), "-W", "-f=${Status}\t${Version}\n", "--", pkg,
            }, { clean_env = true })
            if code ~= 0 or not out then return false, nil end
            local status, rawVer = out:match("^([^\t]+)\t([^\r\n]+)")
            if status and status:find("install ok installed", 1, true) then
                return true, util.trim(rawVer or "")
            end
            return false, nil
        end

        local function snapshot_installed()
            local out, code = scope:capture({
                tool("dpkg-query"), "-W", "-f=${Package}\t${Status}\t${Version}\n",
            }, { clean_env = true })
            if code ~= 0 or not out then
                error("E_CHANNEL_SNAPSHOT_FAILED: dpkg-query -W failed (exit " .. tostring(code) .. "); refusing to assume empty host package set")
            end
            local set, vers = {}, {}
            for _, line in ipairs(util.lines(out)) do
                local pkg, status, ver = line:match("^([^\t]+)\t([^\t]+)\t?(.*)$")
                if pkg and status and status:find("install ok installed", 1, true) then
                    local p = util.trim(pkg)
                    set[p] = true
                    vers[p] = util.trim(ver or "")
                end
            end
            return set, vers, util.sha256(out)
        end

        local function wrap_sudo(cmd)
            return ext.wrap_sudo(scope, cmd)
        end

        local function with_host_lock(ctx, fn)
            return ext.with_host_lock(ctx, "apt", fn)
        end

        local function detect_distro_codename(repoSpec, opts)
            if opts and opts.codename and opts.codename ~= "" then return tostring(opts.codename) end
            local osRel = (repoSpec and repoSpec.os_release_path) or facts.os_release_path
            local txt = (osRel and osRel ~= "" and fs.read(osRel)) or ""
            local ub = txt:match('UBUNTU_CODENAME=([%w_%-]+)')
            if ub and ub ~= "" then return ub end
            local vc = txt:match('VERSION_CODENAME=([%w_%-]+)')
            if vc and vc ~= "" then return vc end
            return nil
        end

        local function resolve_keyring_path(repoSpec)
            if repoSpec.keyring_path and repoSpec.keyring_path ~= "" then return tostring(repoSpec.keyring_path) end
            if repoSpec.keyring_file and facts.keyrings_dir then
                return util.join(facts.keyrings_dir, tostring(repoSpec.keyring_file))
            end
            return ""
        end

        local function render_deb822_sources(repoSpec, codename)
            local baseUrl = tostring(repoSpec.base_url or ""):gsub("/+$", "")
            local major = tostring(repoSpec.llvm_major or repoSpec.major or "")
            local keyring = resolve_keyring_path(repoSpec)
            local archs = type(repoSpec.architectures) == "table" and table.concat(repoSpec.architectures, " ") or "amd64 arm64"
            local isUnstable = (codename == "unstable" or codename == "testing" or codename == "forky")
            local uriCodename = isUnstable and "unstable" or codename
            local linkPart = isUnstable and "" or ("-" .. codename)
            local verPart = (major ~= "" and repoSpec.version_suffix ~= "") and ("-" .. major) or tostring(repoSpec.version_suffix or "")
            local suite = tostring(repoSpec.suite_prefix or "llvm-toolchain") .. linkPart .. verPart
            local comp = tostring(repoSpec.components or "main")
            return table.concat({
                "Types: deb",
                "Architectures: " .. archs,
                "Signed-By: " .. keyring,
                "URIs: " .. baseUrl .. "/" .. uriCodename .. "/",
                "Suites: " .. suite,
                "Components: " .. comp,
                "",
            }, "\n"), suite
        end

        local function ensure_apt_repo(ctx, repoSpec, opts)
            if type(repoSpec) ~= "table" then return nil end
            local codename = detect_distro_codename(repoSpec, opts) or repoSpec.default_codename
            if not codename or codename == "" then
                error("E_CHANNEL_REPO_UNSUPPORTED: cannot determine Debian/Ubuntu codename for custom APT repo " .. tostring(repoSpec.base_url))
            end
            if type(repoSpec.supported_codenames) == "table" and #repoSpec.supported_codenames > 0 then
                local okCode = false
                for _, c in ipairs(repoSpec.supported_codenames) do
                    if c == codename then okCode = true; break end
                end
                if not okCode then
                    error("E_CHANNEL_REPO_UNSUPPORTED: distro codename '" .. codename .. "' is not in supported_codenames for " .. tostring(repoSpec.base_url))
                end
            end
            local keyring = resolve_keyring_path(repoSpec)
            if keyring ~= "" and opts and opts.gpg_key_bytes and #opts.gpg_key_bytes > 0 and not fs.isfile(keyring) then
                fs.mkdirs(util.dirname(keyring))
                fs.write(keyring, opts.gpg_key_bytes)
            end
            local sourcesText, suite = render_deb822_sources(repoSpec, codename)
            local sourcesPath = tostring(repoSpec.sources_path or "")
            local sDir = repoSpec.sources_dir or facts.sources_dir
            if sourcesPath == "" and sDir then
                sourcesPath = util.join(sDir, tostring(repoSpec.name or "custom") .. "-" .. codename .. ".sources")
            end
            if sourcesPath ~= "" and (not fs.isfile(sourcesPath) or fs.read(sourcesPath) ~= sourcesText) then
                fs.mkdirs(util.dirname(sourcesPath))
                fs.write(sourcesPath, sourcesText)
                local updCmd = wrap_sudo({ tool("apt-get"), "update" })
                local rc = scope:exec(updCmd, {
                    env = { DEBIAN_FRONTEND = "noninteractive" },
                    log = ctx and ctx.log,
                    check = false,
                    clean_env = true,
                })
                if rc ~= 0 then
                    error("E_PRIVILEGE_REQUIRED: apt-get update failed (exit " .. tostring(rc) .. ") after configuring " .. sourcesPath)
                end
            end
            return { codename = codename, suite = suite, sources_path = sourcesPath, keyring_path = keyring }
        end

        local function install_pkg(ctx, pkgSpec, opts)
            opts = opts or {}
            local pkgs = {}
            if type(pkgSpec) == "table" and type(pkgSpec.packages) == "table" and #pkgSpec.packages > 0 then
                for _, p in ipairs(pkgSpec.packages) do pkgs[#pkgs + 1] = tostring(p) end
            else
                local single = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.apt) or tostring(pkgSpec or "")
                if single ~= "" then pkgs[1] = single end
            end
            if #pkgs == 0 then
                error("channels/apt: invalid package name: empty")
            end
            for _, p in ipairs(pkgs) do
                if p == "" or p:sub(1, 1) == "-" then
                    error("channels/apt: invalid package name: " .. tostring(p))
                end
            end
            local pkg = pkgs[1]
            local repoSpec = (type(pkgSpec) == "table" and pkgSpec.apt_repo) or opts.apt_repo

            local snapAt = os.time()
            local missing = {}
            local primaryRawVer = nil
            for _, p in ipairs(pkgs) do
                local okI, rv = query_installed(p)
                if not okI then
                    missing[#missing + 1] = p
                elseif p == pkg then
                    primaryRawVer = rv
                end
            end
            local beforeSet, afterSet, afterVers, dbFp
            if #missing > 0 then
                if not (ctx and ctx.allow_host_install == true) and not opts.allow_host_install then
                    error("E_HOST_MUTATION_FORBIDDEN: Debian package(s) '" .. table.concat(missing, " ")
                          .. "' not installed on host; re-run with --allow-host-install or install manually: sudo apt-get install -y " .. table.concat(missing, " "))
                end
                with_host_lock(ctx, function()
                    missing = {}
                    for _, p in ipairs(pkgs) do
                        local okI, rv = query_installed(p)
                        if not okI then missing[#missing + 1] = p elseif p == pkg then primaryRawVer = rv end
                    end
                    if #missing == 0 then
                        beforeSet, afterVers, dbFp = snapshot_installed()
                        afterSet = beforeSet
                        return
                    end
                    if repoSpec then ensure_apt_repo(ctx, repoSpec, opts) end
                    beforeSet = snapshot_installed()
                    local cmd = { tool("apt-get"), "install", "-y", "--" }
                    for _, p in ipairs(missing) do cmd[#cmd + 1] = p end
                    cmd = wrap_sudo(cmd)
                    local rc = scope:exec(cmd, {
                        env = { DEBIAN_FRONTEND = "noninteractive" },
                        log = ctx and ctx.log,
                        check = false,
                        clean_env = true,
                    })
                    if rc ~= 0 then
                        error("E_PRIVILEGE_REQUIRED: apt-get install failed (exit " .. tostring(rc)
                              .. ") for '" .. table.concat(missing, " ") .. "' (run as root or install sys-ports/sudo-cli)")
                    end
                    local okP, rvP = query_installed(pkg)
                    if not okP then
                        error("channels/apt: package '" .. pkg .. "' still not present after apt-get install")
                    end
                    primaryRawVer = rvP
                    afterSet, afterVers, dbFp = snapshot_installed()
                end)
            else
                beforeSet, afterSet, afterVers = {}, {}, {}
                for _, p in ipairs(pkgs) do
                    beforeSet[p] = true; afterSet[p] = true
                    local _, rv = query_installed(p)
                    if rv then afterVers[p] = rv end
                end
            end

            local rawVer = primaryRawVer
            local normVer = normalize_deb_version(rawVer)
            local verRange = opts.version_range or (ctx and ctx.doc and ctx.doc.version_range)
            if verRange and normVer ~= "" and not version.satisfies(normVer, verRange) then
                error("E_CHANNEL_VERSION_MISMATCH: apt package '" .. pkg .. "' version " .. normVer
                      .. " (raw " .. tostring(rawVer) .. ") violates required range " .. tostring(verRange))
            end

            local allFiles = {}
            for _, p in ipairs(pkgs) do
                local filesOut, fCode = scope:capture({ tool("dpkg-query"), "-L", "--", p }, { clean_env = true })
                if fCode ~= 0 then
                    error("channels/apt: dpkg-query -L failed for '" .. p .. "'")
                end
                for _, line in ipairs(util.lines(filesOut or "")) do allFiles[#allFiles + 1] = line end
            end
            local projected = ext.project_package_files(ctx, allFiles, opts)
            projected.actual_version = normVer ~= "" and normVer or rawVer
            projected.external_origin = "apt:" .. pkg .. "=" .. tostring(rawVer)
            projected.channel = { provider = "plugins/channels/apt", package = pkg, packages = pkgs, raw_version = rawVer, apt_repo = repoSpec and repoSpec.base_url or nil }
            projected.system_effects = { "apt:" .. table.concat(pkgs, ",") }
            local instVers = {}
            for _, p in ipairs(pkgs) do
                if afterVers and afterVers[p] then instVers[p] = afterVers[p] end
            end
            projected.host_provenance = ext.build_host_provenance(
                "plugins/channels/apt",
                pkgs,
                beforeSet,
                afterSet,
                ctx and ctx.prev_host_provenance,
                { snapshot_before_at = snapAt, installed_versions = instVers, db_fingerprint = dbFp }
            )
            ext.record_host_refs(ctx, "plugins/channels/apt", pkgs)
            return projected
        end

        local function is_essential_or_depended(pkg, approvedSet)
            local metaOut, mCode = scope:capture({
                tool("dpkg-query"), "-W", "-f=${Essential}\t${Priority}\n", "--", pkg,
            }, { clean_env = true })
            if mCode ~= 0 or not metaOut then
                return true, "dpkg-query metadata lookup failed (fail-closed conservative KEEP)"
            end
            local ess, prio = metaOut:match("^([^\t]*)\t([^\r\n]*)")
            local prioTrim = util.trim(prio or "")
            if util.trim(ess or "") == "yes" or prioTrim == "required" or prioTrim == "important" then
                return true, "essential/required/important Debian system package"
            end
            -- Dry-run `apt-get -s remove --no-remove-essential` to prove `actual_to_remove ⊆ approved_candidates`.
            local simOut, simCode = scope:capture({
                tool("apt-get"), "-s", "remove", "--no-remove-essential", "--", pkg,
            }, { env = { DEBIAN_FRONTEND = "noninteractive", LC_ALL = "C" }, clean_env = true })
            if simCode ~= 0 then
                return true, "apt-get simulation refused removal"
            end
            local extraRemoved = {}
            for line in (tostring(simOut or "") .. "\n"):gmatch("([^\r\n]+)\r?\n") do
                local remPkg = line:match("^Remv%s+([^%s]+)")
                if remPkg then
                    local basePkg = remPkg:match("^([^:]+)") or remPkg
                    if remPkg ~= pkg and basePkg ~= pkg and not (approvedSet and (approvedSet[remPkg] or approvedSet[basePkg])) then
                        extraRemoved[#extraRemoved + 1] = remPkg
                    end
                end
            end
            if #extraRemoved > 0 then
                return true, "still required by host package(s): " .. table.concat(extraRemoved, ", ")
            end
            return false, nil
        end

        local function uninstall_host_pkgs(ctx, pkgNames, opts)
            opts = opts or {}
            local willRemove, removed, kept = {}, {}, {}
            local approvedSet = {}
            for _, rawPkg in ipairs(pkgNames or {}) do
                local p = util.trim(tostring(rawPkg or ""))
                if p ~= "" and p:sub(1, 1) ~= "-" then approvedSet[p] = true end
            end
            with_host_lock(ctx, function()
                for _, rawPkg in ipairs(pkgNames or {}) do
                    local pkg = util.trim(tostring(rawPkg or ""))
                    if pkg ~= "" and pkg:sub(1, 1) ~= "-" then
                        local okInst, curRawVer = query_installed(pkg)
                        if not okInst then
                            kept[#kept + 1] = { package = pkg, reason = "not installed on host" }
                        else
                            local crossBlocked, crossReason = ext.check_cross_store_refs(ctx, "plugins/channels/apt", pkg)
                            local prov = opts.provenance_by_pkg and opts.provenance_by_pkg[pkg] or nil
                            local contOk, contReason = ext.check_entity_continuity(pkg, curRawVer, prov)
                            if crossBlocked then
                                kept[#kept + 1] = { package = pkg, reason = crossReason }
                            elseif not contOk then
                                kept[#kept + 1] = { package = pkg, reason = contReason }
                            else
                                local _, _, fpBefore = snapshot_installed()
                                local blocked, reason = is_essential_or_depended(pkg, approvedSet)
                                if blocked then
                                    if opts.strict_purge_host and not opts.dry_run then
                                        error("E_HOST_PACKAGE_PROTECTED: apt package '" .. pkg .. "' is protected: " .. tostring(reason))
                                    end
                                    kept[#kept + 1] = { package = pkg, reason = reason }
                                elseif opts.dry_run then
                                    willRemove[#willRemove + 1] = pkg
                                else
                                    local _, _, fpCheck = snapshot_installed()
                                    if fpCheck ~= fpBefore then
                                        kept[#kept + 1] = { package = pkg, reason = "OS package DB changed between dry-run and remove (conservative KEEP)" }
                                    else
                                        local cmd = wrap_sudo({ tool("apt-get"), "remove", "-y", "--no-remove-essential", "--", pkg })
                                        local rc = scope:exec(cmd, {
                                            env = { DEBIAN_FRONTEND = "noninteractive" },
                                            check = false,
                                            clean_env = true,
                                        })
                                        if rc == 0 then
                                            removed[#removed + 1] = pkg
                                            ext.prune_host_ref(ctx, "plugins/channels/apt", pkg)
                                        elseif rc == 100 or opts.strict_purge_host then
                                            error("E_PRIVILEGE_REQUIRED: apt-get remove failed (exit " .. tostring(rc) .. ") for '" .. pkg .. "'")
                                        else
                                            kept[#kept + 1] = { package = pkg, reason = "apt-get remove failed (exit " .. tostring(rc) .. ")" }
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

        local function liveness_check(m)
            if not (m and type(m.channel) == "table" and m.channel.provider == "plugins/channels/apt") then
                return nil
            end
            local ok, rawVer = query_installed(m.channel.package)
            if not ok then
                return { ok = false, reason = "apt package '" .. tostring(m.channel.package) .. "' was removed from host" }
            end
            if m.channel.raw_version and rawVer ~= m.channel.raw_version then
                return { ok = false, reason = "apt package '" .. tostring(m.channel.package) .. "' drifted (" .. tostring(m.channel.raw_version) .. " -> " .. tostring(rawVer) .. ")" }
            end
            return { ok = true }
        end

        local function probe_binding(_, pkgSpec)
            local pkg = type(pkgSpec) == "table" and (pkgSpec.package or pkgSpec.apt) or tostring(pkgSpec or "")
            if pkg == "" or pkg:sub(1, 1) == "-" then return { installed = false } end
            local ok, rawVer = query_installed(pkg)
            if not ok then return { installed = false } end
            local normVer = normalize_deb_version(rawVer)
            return {
                installed = true,
                actual_version = normVer ~= "" and normVer or rawVer,
                origin = "apt:" .. pkg .. "=" .. tostring(rawVer),
            }
        end

        local api = {
            name = "apt",
            query = query_installed,
            probe_binding = probe_binding,
            render_deb822_sources = render_deb822_sources,
            ensure_apt_repo = ensure_apt_repo,
            install = install_pkg,
            uninstall_host_pkgs = uninstall_host_pkgs,
        }
        return {
            api = api,
            hooks = { liveness_check = { fn = liveness_check, priority = 10 } },
            services = {
                os_pkg_mgr = { apt = { name = "apt", impl = api, priority = 10 } },
                channel = { apt = { name = "apt", impl = api, priority = 10 } },
            },
        }
    end,
}
