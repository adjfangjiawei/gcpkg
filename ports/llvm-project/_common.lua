-- ports/llvm-project/_common.lua
-- Pure behavior-only functional-point atomic & multi-mode build engine for LLVM 23.1.7.
-- Strictly aligned with architecture_refactor_plan.md §7.1-§7.2:
--   - `external`  : Stage-0 host LLVM/Clang probe binding
--   - `binary`    : Stage-0 portable Store install from official GitHub LLVM-23.1.7 prebuilt tarballs
--   - `apt-llvm`  : Official https://apt.llvm.org/ Debian/Ubuntu repository mode (SHA-256 verified GPG key via @http/@hash + DEB822 .sources + versioned *-23 packages via plugins/channels/apt; ZERO bare `wget | sudo ./llvm.sh`!)
--   - `source`    : Functional-point atomic Store build from llvm-project-23.1.7.src.tar.xz (ZERO top-level monolith CMake!)
--   - 10 OS channels (`apt`/`dnf`/`pacman`/`brew`/`apk`/`zypper`/`pkg`/`winget`/`choco`/`scoop`)
-- ZERO static values in Lua: all URLs, SHA-256s, apt.llvm.org specs & ~140 atom specs live in facts.yaml.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local M = {}

local function family_dir_for(ctx)
    local cur = ctx.port_dir or "."
    for _ = 1, 6 do
        if ctx.fs and ctx.fs.isfile(util.join(cur, "facts.yaml")) then return cur end
        local parent = util.dirname(cur)
        if not parent or parent == "" or parent == cur then break end
        cur = parent
    end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "facts.yaml")) then
        return ctx.family_dir
    end
    return util.dirname(ctx.port_dir or ".")
end

local function load_facts(ctx)
    local p = util.join(family_dir_for(ctx), "facts.yaml")
    local txt = ctx.fs and ctx.fs.read(p) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(p)) end
    return yaml.parse(txt) or {}
end

local function check_version_range(ctx, facts)
    local ver = tostring(ctx.version or facts.version or "")
    local rng = facts.version_range or (ctx.doc and ctx.doc.version_range)
    if ver ~= "" and rng and not version.satisfies(ver, rng) then
        error("E_VERSION_OUT_OF_RANGE: " .. tostring(ctx.port_id) .. " version " .. ver .. " outside " .. tostring(rng))
    end
    return ver
end

local function exe_ext(ctx, facts)
    local osName = (ctx.target_facts and ctx.target_facts.os) or "linux"
    local m = (facts.artifacts and facts.artifacts.exe_ext_by_os) or {}
    return m[osName] or m.default or ""
end

local function comp_key(ctx)
    local pid = tostring(ctx.port_id or ctx.name or "")
    local sub = pid:match("^ports/llvm%-project/(.+)$")
    if sub and sub ~= "" then return sub end
    return assert(pid:match("([^/]+)$"), "E_PORT_INVALID: cannot derive LLVM subport key from " .. pid)
end

local function select_binary_release(ctx, facts)
    local tgt = ctx.target_facts or {}
    local key = tostring(tgt.os or "linux") .. "-" .. tostring(tgt.arch or "x86_64")
    local rel = facts.binary_releases and facts.binary_releases[key]
    if not rel then
        error("E_BINARY_UNSUPPORTED_PLATFORM: no official LLVM 23.1.7 binary release for " .. key)
    end
    return rel, key
end

local function stage_bins(ctx, facts, binList, hostOrigin)
    local ext = exe_ext(ctx, facts)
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
        ctx.fs.mkdirs(util.dirname(p))
        ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
    end
    return incs, libdirs
end

local function install_via_apt_llvm(ctx, facts, pkgs)
    local repo = assert(facts.apt_llvm_org, "E_PORT_MISSING_DATA_YAML: facts.yaml missing apt_llvm_org")
    local apt = ctx.use(facts.deps.apt_channel)
    local http = ctx.use(facts.deps.http_cap)
    local hash = ctx.use(facts.deps.hash_cap)
    local gpgDst = util.join(ctx.build_dir, tostring(repo.keyring_file or "apt.llvm.org.asc"))
    ctx.fs.mkdirs(ctx.build_dir)
    http.download(repo.gpg_key_url, gpgDst, { log = ctx.log })
    local got = hash.sha256(gpgDst)
    if got ~= repo.gpg_key_sha256 then
        error("E_HASH_MISMATCH: apt.llvm.org GPG key sha256 mismatch (expected " .. tostring(repo.gpg_key_sha256) .. ", got " .. tostring(got) .. ")")
    end
    local gpgBytes = ctx.fs.read(gpgDst)
    local codename = (ctx.target_facts and ctx.target_facts.distro_codename) or repo.default_codename
    return apt.install(ctx, { packages = pkgs, apt_repo = repo }, {
        gpg_key_bytes = gpgBytes,
        codename = codename,
        version_range = facts.version_range,
    })
end

local function formal_install_apt_llvm(ctx, facts, ver, pkgs, binList, cspec)
    local repo = assert(facts.apt_llvm_org, "E_PORT_MISSING_DATA_YAML: facts.yaml missing apt_llvm_org")
    local apt = ctx.use(facts.deps.apt_channel)
    ctx.use(facts.deps.http_cap)
    ctx.use(facts.deps.hash_cap)
    if ctx.faults and ctx.faults.host_pkg_drifted then
        error("E_SYSTEM_PACKAGE_DRIFT: virtual apt.llvm.org package '" .. tostring(pkgs[1]) .. "' drifted on host")
    end
    if ctx.target_facts and ctx.target_facts.allow_host_install == false then
        error("E_HOST_MUTATION_FORBIDDEN: installing '" .. table.concat(pkgs, ",") .. "' via https://apt.llvm.org/ requires --allow-host-install")
    end
    local cached = not (ctx.faults and ctx.faults.network_down)
    ctx.sim:fetch_source(repo.gpg_key_url, repo.gpg_key_sha256, { cached = cached })
    local codename = (ctx.target_facts and ctx.target_facts.distro_codename) or repo.default_codename
    local suite = tostring(repo.suite_prefix) .. "-" .. tostring(codename) .. "-" .. tostring(repo.major)
    if apt and type(apt.render_deb822_sources) == "function" then
        local _, s = apt.render_deb822_sources(repo, codename)
        if s then suite = s end
    end
    ctx.intent.record("apt_repo.configure", tostring(repo.base_url) .. "/" .. tostring(codename) .. "/", {
        suite = suite,
        gpg_key_sha256 = repo.gpg_key_sha256,
        official_script_sha256 = repo.official_script_sha256,
    }, "ok")
    local origin = repo.virtual_host_bin_dir
    local bins, binMap = stage_bins(ctx, facts, binList or {}, origin)
    local incs, libdirs = {}, {}
    if cspec then incs, libdirs = stage_libs(ctx, facts, cspec) end
    ctx.intent.record("channel.install", "apt-llvm:" .. table.concat(pkgs, ","), {
        port = ctx.port_id, version = ver, packages = pkgs, suite = suite,
    }, "ok")
    return {
        scope = "system",
        portable = false,
        actual_version = ver,
        external_origin = origin,
        binaries = bins,
        bin_map = binMap,
        includes = incs,
        libdirs = libdirs,
        runtime_libdirs = libdirs,
        libs = (cspec and cspec.libs) or {},
        exports_link_artifacts = (cspec ~= nil and cspec.kind ~= "tool"),
    }
end

function M.component()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local ckey = comp_key(ctx)
            local src = facts.source or {}
            return {
                version = check_version_range(ctx, facts),
                component = ckey,
                mode = ctx.mode or (ctx.doc and ctx.doc.default_mode),
                url = src.url,
                sha256 = src.sha256,
            }
        end,

        build = function(ctx)
            local facts = load_facts(ctx)
            check_version_range(ctx, facts)
            local ckey = comp_key(ctx)
            local cspec = assert(facts.components and facts.components[ckey], "missing LLVM component " .. ckey)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)

            if cspec.kind == "submeta" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
                local bins, binMap = {}, {}
                for _, depId in ipairs(cspec.forward_deps or {}) do
                    local d = ctx.dep(depId)
                    if d then
                        for _, b in ipairs(d.binaries or {}) do bins[#bins + 1] = b end
                        for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
                    end
                end
                return { scope = "store", portable = true, meta = true, binaries = util.uniq(bins), bin_map = binMap, exports_link_artifacts = false }
            end

            if mode == "external" then
                return ctx.use(facts.deps.external_channel).bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
            if mode == "apt-llvm" then
                local pkg = (cspec.channels and cspec.channels["apt-llvm"]) or (facts.apt_llvm_org and facts.apt_llvm_org.packages and facts.apt_llvm_org.packages[1])
                return install_via_apt_llvm(ctx, facts, { pkg })
            end
            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                local pkg = (cspec.channels and cspec.channels[mode]) or chDef.package
                return ctx.use(chDef.plugin).install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = pkg })
            end
            if mode == "source" then
                local ht = ctx.use(facts.deps.http_tar)
                local src = facts.source or {}
                local srcDir = ht.acquire(ctx, {
                    url = src.url,
                    sha256 = src.sha256,
                    strip = src.strip,
                    extract_paths = cspec.extract_paths,
                })
                if cspec.kind == "config" then
                    local incs, libdirs = stage_libs(ctx, facts, cspec)
                    return { scope = "store", portable = true, includes = incs, libdirs = libdirs }
                end
                local cc = ctx.use(facts.deps.cc_bootstrap)
                local srcs = ctx.fs.glob(util.join(srcDir, cspec.subdir, "**", "*.cpp")) or {}
                if cspec.kind == "tool" then
                    local ext = exe_ext(ctx, facts)
                    local binDir = util.join(ctx.prefix, "bin")
                    local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
                    ctx.fs.mkdirs(binDir)
                    local binMap = {}
                    for _, b in ipairs(cspec.binaries or {}) do
                        local outExe = util.join(binDir, b .. ext)
                        if #srcs > 0 then
                            cc.executable({
                                sources = { srcs[1] },
                                includes = { util.join(srcDir, cspec.subdir), util.join(srcDir, "llvm", "include") },
                                std = "c++17",
                                output = outExe,
                                cwd = srcDir,
                                build_dir = ctx.build_dir,
                                exec = ctx.exec,
                                env = ctx.env,
                                log = ctx.log,
                            })
                        end
                        binMap[b] = util.join(finalBin, b .. ext)
                    end
                    return { scope = "store", portable = true, binaries = { finalBin }, bin_map = binMap, exports_link_artifacts = false }
                end
                local incs, libdirs = stage_libs(ctx, facts, cspec)
                return {
                    scope = "store", portable = true, linkage = (cspec.kind == "rt") and "shared" or "static",
                    includes = incs, libdirs = libdirs, runtime_libdirs = (cspec.kind == "rt") and libdirs or {},
                    libs = cspec.libs or {},
                }
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local ckey = comp_key(ctx)
            local cspec = assert(facts.components and facts.components[ckey], "missing LLVM component " .. ckey)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)

            if cspec.kind == "submeta" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
                local bins, binMap = {}, {}
                for _, depId in ipairs(cspec.forward_deps or {}) do
                    local d = ctx.dep(depId)
                    if d then
                        for _, b in ipairs(d.binaries or {}) do bins[#bins + 1] = b end
                        for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
                    end
                end
                ctx.intent.record("meta.forward", ckey, { version = ver, tools = #util.keys(binMap) }, "ok")
                return { scope = "store", portable = true, meta = true, binaries = util.uniq(bins), bin_map = binMap, exports_link_artifacts = false }
            end

            if mode == "external" then
                ctx.use(facts.deps.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external LLVM component " .. ckey)
                end
                local origin = (cspec.kind == "tool") and facts.external.virtual_host_bin_dir or facts.external.virtual_host_lib_dir
                local bins, binMap = stage_bins(ctx, facts, cspec.binaries, origin)
                local incs, libdirs = stage_libs(ctx, facts, cspec)
                ctx.intent.record("external.bind", origin, { port = ctx.port_id, component = ckey, version = ver }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = origin,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = libdirs,
                    libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
                }
            end

            if mode == "apt-llvm" then
                local pkg = (cspec.channels and cspec.channels["apt-llvm"]) or (facts.apt_llvm_org and facts.apt_llvm_org.packages and facts.apt_llvm_org.packages[1])
                return formal_install_apt_llvm(ctx, facts, ver, { pkg }, cspec.binaries, cspec)
            end

            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package)
                    or (cspec.channels and cspec.channels[mode]) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local bins, binMap = stage_bins(ctx, facts, cspec.binaries, chDef.virtual_host_bin_dir)
                local incs, libdirs = stage_libs(ctx, facts, cspec)
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                    port = ctx.port_id, component = ckey, package = pkgName,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = chDef.virtual_host_bin_dir,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = libdirs,
                    libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
                }
            end

            if mode == "source" then
                ctx.use(facts.deps.http_tar)
                if cspec.kind ~= "config" then ctx.use(facts.deps.cc_bootstrap) end
                local src = facts.source or {}
                ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
                local bins, binMap = stage_bins(ctx, facts, cspec.binaries, nil)
                local incs, libdirs = stage_libs(ctx, facts, cspec)
                ctx.intent.record(cspec.kind == "config" and "source.extract" or "atomic.compile", "llvm-23/" .. ckey, {
                    component = ckey, version = ver, subdir = cspec.subdir, sha256 = src.sha256,
                }, "ok")
                return {
                    scope = "store", portable = true, linkage = (cspec.kind == "rt") and "shared" or ((cspec.kind == "lib") and "static" or nil),
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs,
                    runtime_libdirs = (cspec.kind == "rt") and libdirs or {},
                    libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
                }
            end

            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

local function aggregate_subports(ctx, facts)
    local umb = (facts.artifacts and facts.artifacts.umbrella_subports) or {}
    local bins, binMap, incs, libdirs, rdirs = {}, {}, {}, {}, {}
    local function merge_dep(depId, required)
        local d = ctx.dep(depId)
        if not d then
            if required then error("E_UNDECLARED_PLUGIN_DEPENDENCY: LLVM source umbrella requires " .. tostring(depId)) end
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
    return util.uniq(bins), binMap, util.uniq(incs), util.uniq(libdirs), util.uniq(rdirs)
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            local out = { port = ctx.port_id, mode = mode, version = check_version_range(ctx, facts) }
            if mode == "binary" then
                local rel, plat = select_binary_release(ctx, facts)
                out.platform, out.url, out.sha256 = plat, rel.url, rel.sha256
            end
            return out
        end,

        build = function(ctx)
            local facts = load_facts(ctx)
            check_version_range(ctx, facts)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            if mode == "external" then
                return ctx.use(facts.deps.external_channel).bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
            if mode == "binary" then
                local rel = select_binary_release(ctx, facts)
                local ht = ctx.use(facts.deps.http_tar)
                local srcDir = ht.acquire(ctx, { url = rel.url, sha256 = rel.sha256, strip = rel.strip })
                for _, sub in ipairs({ "bin", "lib", "include" }) do
                    local sp = util.join(srcDir, sub)
                    if ctx.fs.isdir(sp) then ctx.fs.copy_tree(sp, util.join(ctx.prefix, sub)) end
                end
                local ext = exe_ext(ctx, facts)
                local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
                local binMap = {}
                for _, b in ipairs(facts.artifacts.external_binaries or {}) do binMap[b] = util.join(finalBin, b .. ext) end
                return { scope = "store", portable = true, binaries = { finalBin }, bin_map = binMap, exports_link_artifacts = false }
            end
            if mode == "apt-llvm" then
                return install_via_apt_llvm(ctx, facts, facts.apt_llvm_org.packages)
            end
            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                return ctx.use(chDef.plugin).install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package })
            end
            if mode == "source" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
                local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts)
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                    exports_link_artifacts = false,
                }
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)

            if mode == "external" then
                ctx.use(facts.deps.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external LLVM 23 toolchain")
                end
                local bins, binMap = stage_bins(ctx, facts, facts.artifacts.external_binaries, facts.external.virtual_host_bin_dir)
                ctx.intent.record("external.bind", facts.external.virtual_host_bin_dir, {
                    port = ctx.port_id, version = ver, binaries = facts.artifacts.external_binaries,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = facts.external.virtual_host_bin_dir,
                    binaries = bins, bin_map = binMap, exports_link_artifacts = false,
                }
            end

            if mode == "binary" then
                local rel, plat = select_binary_release(ctx, facts)
                ctx.use(facts.deps.http_tar)
                ctx.sim:fetch_source(rel.url, rel.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
                local bins, binMap = stage_bins(ctx, facts, facts.artifacts.external_binaries, nil)
                ctx.intent.record("binary.install", "llvm-23.1.7-" .. plat, {
                    version = ver, platform = plat, sha256 = rel.sha256, tools = #util.keys(binMap),
                }, "ok")
                return {
                    scope = "store", portable = true, binaries = bins, bin_map = binMap, exports_link_artifacts = false,
                }
            end

            if mode == "apt-llvm" then
                return formal_install_apt_llvm(ctx, facts, ver, facts.apt_llvm_org.packages, facts.artifacts.external_binaries, nil)
            end

            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host LLVM package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local bins, binMap = stage_bins(ctx, facts, facts.artifacts.external_binaries, chDef.virtual_host_bin_dir)
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                    port = ctx.port_id, package = pkgName, version = ver,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = chDef.virtual_host_bin_dir,
                    binaries = bins, bin_map = binMap, exports_link_artifacts = false,
                }
            end

            if mode == "source" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
                local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts)
                local marker = util.join(ctx.prefix, facts.artifacts.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(marker))
                ctx.fs.write(marker, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", "llvm-23-source-store", { version = ver, tools = #util.keys(binMap) }, "ok")
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                    exports_link_artifacts = false,
                }
            end

            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
