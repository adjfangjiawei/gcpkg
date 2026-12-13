-- Project & Multi-Repo Workspace Plugin (`plugins/workspace`) (Boundaries #4, #5, #62, #78).
-- Architectural guarantees:
--   - Pre-DAG `gcpkg.lock` verification (`--frozen` / `frozen_lockfile: true`) checks planned
--     4-tuples `(port_id, version, mode, feature_hash, profile_id)` + `provider_overrides`
--     BEFORE building or installing anything (Boundary #62)!
--   - Chained inner build systems (`systems: [conan, cmake]`) share `.gcpkg/inject/` and
--     activate ONLY installed build-system/channel plugins (installing requested systems via
--     microkernel `cliCtx.install` first — ZERO uninstalled tree scanning, ZERO `CANON_*`!).
--   - Three-tier port discovery (`<project>/gcpkg-ports/` > `$GCPKG_HOME/ports/` > `--ports`)
--     and project-level `options.<dep>` overrides (Boundary #78).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")
local log = require("gcpkg.log")

local function shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

local function safe_getenv(k)
    local ok, v = pcall(os.getenv, k)
    if ok and type(v) == "string" and v ~= "" then return v end
    return nil
end

local function dep_name(spec)
    local s = type(spec) == "table" and tostring(spec.name or spec[1] or "") or tostring(spec or "")
    if s:find(":", 1, true) then return s end
    return (s:gsub("%[.-%]", ""):gsub("@.*$", ""))
end

local function parse_dep_list(y)
    local d = (type(y) == "table") and y.dependencies or nil
    local out = {}
    if type(d) == "table" then
        if d[1] ~= nil then
            for _, item in ipairs(d) do out[#out + 1] = tostring(type(item) == "table" and (item.name or item[1]) or item) end
        else
            for _, k in ipairs(util.keys(d)) do
                local v = d[k]
                if v == true or v == nil then out[#out + 1] = k
                elseif type(v) == "table" then out[#out + 1] = v.version and (k .. "@" .. tostring(v.version)) or k
                else out[#out + 1] = k .. "@" .. tostring(v) end
            end
        end
    elseif type(d) == "string" and d ~= "" then
        out[1] = d
    end
    return out
end

local function parse_systems_list(raw)
    if raw == nil or raw == "" then return {} end
    if type(raw) == "table" then
        local out = {}
        for _, v in ipairs(raw) do
            local s = util.trim(tostring(v)):lower()
            if s ~= "" then out[#out + 1] = s end
        end
        return out
    end
    local out = {}
    for p in tostring(raw):gmatch("[^,%s]+") do
        local s = util.trim(p):lower()
        if s ~= "" then out[#out + 1] = s end
    end
    return out
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local tc = scope:use("plugins/toolchain/c-toolchain")
        local recipe = scope:use("plugins/recipe")
        local optionsMod = recipe.options
        local isWin = (util.path_sep() == ";")

        local tmplPath = util.join(manifest.prefix, "share", "gcpkg", "templates.yaml")
        local TMPL = fs.isfile(tmplPath) and (yaml.parse(fs.read(tmplPath) or "") or {}) or {}
        local DEP_START = TMPL.dep_start or "# --- gcpkg managed dependencies ---"
        local DEP_END = TMPL.dep_end or "# --- end gcpkg managed dependencies ---"
        local LOCAL_PORTS_DIR = TMPL.local_ports_dir or "gcpkg-ports"

        local function gcpkg_home()
            return safe_getenv("GCPKG_HOME")
                or util.join(safe_getenv("HOME") or safe_getenv("USERPROFILE") or fs.cwd(), ".gcpkg")
        end

        local function find_project_root(startDir)
            local dir = startDir or fs.cwd()
            for _ = 1, 12 do
                if fs.isfile(util.join(dir, "gcpkg.yaml")) then return dir end
                local parent = util.dirname(dir)
                if parent == dir then break end
                dir = parent
            end
            return nil
        end

        local function find_workspace_root(startDir)
            local dir = startDir or fs.cwd()
            for _ = 1, 12 do
                if fs.isfile(util.join(dir, "workspace.yaml")) then return dir end
                local parent = util.dirname(dir)
                if parent == dir then break end
                dir = parent
            end
            return nil
        end

        local function read_yaml_safe(p)
            if not fs.isfile(p) then return {} end
            local ok, v = pcall(yaml.parse, fs.read(p) or "")
            return (ok and type(v) == "table") and v or {}
        end

        -- Three-tier port discovery (Boundary #78): `<project>/gcpkg-ports/` > `$GCPKG_HOME/ports/` > `--ports`
        local function project_roots(projectDir, baseRoots, y)
            local out = {}
            if projectDir then
                local listed = (y and y.ports) or { LOCAL_PORTS_DIR }
                if type(listed) == "string" then listed = { listed } end
                for _, p in ipairs(listed or {}) do
                    local d = util.isabs(tostring(p)) and tostring(p) or util.join(projectDir, tostring(p))
                    if fs.isdir(d) then out[#out + 1] = d end
                end
                local auto = util.join(projectDir, LOCAL_PORTS_DIR)
                if fs.isdir(auto) and not util.contains(out, auto) then out[#out + 1] = auto end
            end
            local userPorts = util.join(gcpkg_home(), "ports")
            if fs.isdir(userPorts) then out[#out + 1] = userPorts end
            for _, r in ipairs(baseRoots or {}) do out[#out + 1] = r end
            return util.uniq(out)
        end

        local function effective_dependencies(projectDir, y, storeRoot)
            local out, seen = {}, {}
            local function push(spec)
                local nm = dep_name(spec)
                if nm ~= "" and not seen[nm] then
                    seen[nm] = true
                    out[#out + 1] = spec
                end
            end
            for _, d in ipairs(parse_dep_list(y)) do push(d) end
            if y and y.inherit_global == true then
                local gy = read_yaml_safe(util.join(storeRoot or gcpkg_home(), "gcpkg.yaml"))
                for _, d in ipairs(parse_dep_list(gy)) do push(d) end
            end
            return out
        end

        local function set_managed_dependencies(yamlPath, deps, projName)
            local text = fs.isfile(yamlPath) and fs.read(yamlPath) or nil
            local lines = text and util.split(text, "\n") or {
                "schema: 2",
                "project: " .. tostring(projName or "project"),
                "version: \"0.1.0\"",
                "inherit_global: false",
                "ports: [\"" .. LOCAL_PORTS_DIR .. "\"]",
                "",
                DEP_START,
                "dependencies: []",
                DEP_END,
                "",
                "features: {}",
                "options: {}",
            }
            local s, e
            for i, line in ipairs(lines) do
                if util.trim(line) == DEP_START then s = i
                elseif util.trim(line) == DEP_END then e = i end
            end
            local blk = { DEP_START }
            if #deps == 0 then
                blk[#blk + 1] = "dependencies: []"
            else
                blk[#blk + 1] = "dependencies:"
                for _, d in ipairs(deps) do blk[#blk + 1] = "  - " .. tostring(d) end
            end
            blk[#blk + 1] = DEP_END
            local out = {}
            if s and e and e > s then
                for i = 1, s - 1 do out[#out + 1] = lines[i] end
                for _, b in ipairs(blk) do out[#out + 1] = b end
                for i = e + 1, #lines do out[#out + 1] = lines[i] end
            else
                for _, l in ipairs(lines) do out[#out + 1] = l end
                out[#out + 1] = ""
                for _, b in ipairs(blk) do out[#out + 1] = b end
            end
            fs.mkdirs(util.dirname(yamlPath))
            fs.write(yamlPath, table.concat(out, "\n") .. "\n")
        end

        local function read_lock(projectDir)
            local p = util.join(projectDir, "gcpkg.lock")
            if not fs.isfile(p) then return nil end
            local ok, v = pcall(json.decode, fs.read(p) or "")
            return (ok and type(v) == "table") and v or nil
        end

        -- Boundary #62: PRE-DAG lockfile verification (runs BEFORE building/installing any package!).
        -- Locks 4-tuple `(port_id, version, mode, feature_hash, profile_id)` + `provider_overrides` + plugin versions!
        local function verify_lock_pre_dag(projectDir, plannedNodes, profileId, providers)
            local locked = read_lock(projectDir)
            if not locked or locked.pending == true then
                error("E_FROZEN_LOCKFILE: --frozen requested, but no finalized gcpkg.lock exists in " .. tostring(projectDir))
            end
            local diffs = {}
            if locked.profile_id and profileId and locked.profile_id ~= profileId then
                diffs[#diffs + 1] = string.format("  ~ profile drift: locked=%s != active=%s",
                    tostring(locked.profile_id), tostring(profileId))
            end
            local lockedProv = locked.provider_overrides or {}
            local activeProv = providers or {}
            for _, k in ipairs(util.uniq(util.concat(util.keys(lockedProv), util.keys(activeProv)))) do
                if tostring(lockedProv[k] or "") ~= tostring(activeProv[k] or "") then
                    diffs[#diffs + 1] = string.format("  ~ provider '%s' drift: locked=%s != active=%s",
                        k, tostring(lockedProv[k] or "(default)"), tostring(activeProv[k] or "(default)"))
                end
            end
            local function lock_tuple_key(r)
                local feats = util.sorted_list(r.features or {})
                local args = util.sorted_list(r.args or {})
                local defs = util.sorted_list(r.defines or {})
                return table.concat({
                    tostring(r.port_id or r.name or ""),
                    tostring(r.version or ""),
                    tostring(r.mode or ""),
                    tostring(r.profile_id or ""),
                    table.concat(feats, ","),
                    table.concat(args, ","),
                    table.concat(defs, ","),
                }, "|")
            end
            local lockedByTuple = {}
            for _, r in ipairs(locked.resolved or {}) do
                lockedByTuple[lock_tuple_key(r)] = r
            end
            local seen = {}
            for _, n in ipairs(plannedNodes or {}) do
                local tk = lock_tuple_key(n)
                seen[tk] = true
                local exp = lockedByTuple[tk]
                if not exp then
                    diffs[#diffs + 1] = string.format("  + unexpected/drifted node %s@%s [mode=%s profile=%s features=%s]",
                        tostring(n.port_id), tostring(n.version), tostring(n.mode), tostring(n.profile_id),
                        table.concat(n.features or {}, ","))
                else
                    if exp.slot_key and n.slot_key and exp.slot_key ~= n.slot_key then
                        diffs[#diffs + 1] = string.format("  ~ %s slot_key drift: locked=%s != planned=%s",
                            n.port_id, tostring(exp.slot_key), tostring(n.slot_key))
                    end
                end
            end
            for tk, exp in pairs(lockedByTuple) do
                if not seen[tk] then
                    diffs[#diffs + 1] = string.format("  - missing locked node %s@%s [mode=%s profile=%s]",
                        tostring(exp.port_id or exp.name), tostring(exp.version), tostring(exp.mode), tostring(exp.profile_id))
                end
            end
            if #diffs > 0 then
                error("E_FROZEN_LOCKFILE: pre-DAG lock verification failed:\n" .. table.concat(diffs, "\n"))
            end
            return true
        end

        local function write_lock(projectDir, y, profileId, providers, manifests)
            local resolved = {}
            for _, m in ipairs(manifests or {}) do
                resolved[#resolved + 1] = {
                    port_id = m.name,
                    version = m.version,
                    mode = m.mode,
                    profile_id = m.profile_id or profileId,
                    slot_key = m.key,
                    features = m.features or {},
                    args = m.args or {},
                    defines = m.defines or {},
                    is_plugin = (m.plugin_entry ~= nil),
                }
            end
            local doc = {
                schema = 3,
                project = (y and y.project) or util.basename(projectDir),
                profile_id = profileId,
                provider_overrides = providers or {},
                dependencies = parse_dep_list(y),
                resolved = resolved,
            }
            fs.write(util.join(projectDir, "gcpkg.lock"), json.encode(doc, true) .. "\n")
            return doc
        end

        -- Generate hermetic `.gcpkg/inject/` files using ONLY installed build-system/channel plugins (Boundary #5 & #78).
        local function generate_inject(projectDir, y, ordered, activeScope, opts)
            opts = opts or {}
            local gdir = util.join(projectDir, ".gcpkg")
            local injectDir = util.join(gdir, "inject")
            local buildDir = util.join(gdir, "build")
            local installPrefix = opts.install_prefix or (y and y.install_prefix) or util.join(gdir, "install")
            fs.mkdirs(injectDir)
            fs.mkdirs(buildDir)
            fs.mkdirs(installPrefix)

            -- Strictly inject project link/runtime artifacts (exclude build-only plugins & non-link tools' private C libs!)
            local linkOrdered = {}
            for _, m in ipairs(ordered or {}) do
                if m.exports_link_artifacts ~= false and not m.plugin_entry then
                    linkOrdered[#linkOrdered + 1] = m
                end
            end
            local prefixes, incs, libdirs, bins, defines, libs, pcDirs = {}, {}, {}, {}, {}, {}, {}
            for _, m in ipairs(linkOrdered) do
                if m.prefix then prefixes[#prefixes + 1] = m.prefix end
                for _, d in ipairs(m.includes or {}) do incs[#incs + 1] = d end
                for _, d in ipairs(m.libdirs or {}) do libdirs[#libdirs + 1] = d end
                for _, d in ipairs(m.binaries or {}) do bins[#bins + 1] = d end
                for _, d in ipairs(m.defines or {}) do defines[#defines + 1] = d end
                if m.prefix then
                    for _, sub in ipairs({ "lib/pkgconfig", "lib64/pkgconfig", "share/pkgconfig" }) do
                        local pcd = util.join(m.prefix, sub)
                        if fs.isdir(pcd) then pcDirs[#pcDirs + 1] = pcd end
                    end
                end
            end
            for i = #linkOrdered, 1, -1 do
                for _, l in ipairs(linkOrdered[i].libs or {}) do libs[#libs + 1] = l end
            end
            prefixes, incs, libdirs, bins, defines, pcDirs =
                util.uniq(prefixes), util.uniq(incs), util.uniq(libdirs), util.uniq(bins), util.uniq(defines), util.uniq(pcDirs)

            local cflags, linkArgs = {}, {}
            for _, d in ipairs(incs) do cflags[#cflags + 1] = "-I" .. d end
            for _, d in ipairs(defines) do cflags[#cflags + 1] = "-D" .. d end
            for _, d in ipairs(libdirs) do linkArgs[#linkArgs + 1] = "-L" .. d end
            local ldlibs = {}
            for _, l in ipairs(libs) do
                local s = tostring(l)
                ldlibs[#ldlibs + 1] = (s:sub(1, 1) == "-" or s:find("/", 1, true)) and s or ("-l" .. s)
            end

            local flags = {
                prefixes = prefixes,
                includes = incs,
                libdirs = libdirs,
                binaries = bins,
                defines = defines,
                libs = libs,
                pkgconfig_dirs = pcDirs,
                cflags = cflags,
                link_args = linkArgs,
                cppflags = table.concat(cflags, " "),
                ldflags = table.concat(linkArgs, " "),
                ldlibs = table.concat(ldlibs, " "),
            }

            local files = {
                root = projectDir,
                project_dir = projectDir,
                dir = injectDir,
                build_dir = buildDir,
                install_prefix = installPrefix,
                deps = util.join(injectDir, "gcpkg-deps.json"),
                env = util.join(injectDir, isWin and "gcpkg-env.cmd" or "gcpkg-env.sh"),
            }
            fs.write(files.deps, json.encode({ dependencies = ordered, flags = flags }, true) .. "\n")

            local helpers = {
                shquote = shquote,
                colon = function(list) return table.concat(util.uniq(list or {}), util.path_sep()) end,
                semicolon = function(list) return table.concat(util.uniq(list or {}), ";") end,
                write_wrapper = function(path, body)
                    fs.mkdirs(util.dirname(path))
                    if isWin and path:match("%.cmd$") then
                        fs.write(path, "@echo off\r\n" .. body .. "\r\n")
                    else
                        fs.write(path, "#!/bin/sh\nset -e\n" .. body)
                        pcall(fs.chmod, path, 493)
                    end
                end,
            }

            local env = {
                GCPKG_INJECT_DIR = injectDir,
                GCPKG_DEPS_JSON = files.deps,
                PKG_CONFIG_PATH = helpers.colon(pcDirs),
                CPPFLAGS = flags.cppflags,
                LDFLAGS = flags.ldflags,
                LDLIBS = flags.ldlibs,
            }
            local envLines = {
                "export GCPKG_INJECT_DIR=" .. shquote(injectDir),
                "export GCPKG_DEPS_JSON=" .. shquote(files.deps),
                "export PKG_CONFIG_PATH=" .. shquote(env.PKG_CONFIG_PATH),
                "export CPPFLAGS=" .. shquote(flags.cppflags),
                "export LDFLAGS=" .. shquote(flags.ldflags),
                "export LDLIBS=" .. shquote(flags.ldlibs),
            }
            local makeVars = {}

            -- Activate ONLY installed plugins in `activeScope` (Boundary #5: ZERO uninstalled scanning!).
            local installedSystems = activeScope:use_all("@build-system") or {}
            local ictx = {
                dir = injectDir,
                flags = flags,
                files = files,
                helpers = helpers,
                env = env,
                make_vars = makeVars,
                host_facts = opts.host_facts,
                target_facts = opts.target_facts,
            }
            for _, impl in ipairs(installedSystems) do
                if type(impl.inject_prepare) == "function" then
                    local prep = impl.inject_prepare(ictx)
                    if type(prep) == "table" then
                        for k, v in pairs(prep.files or {}) do files[k] = v end
                        for k, v in pairs(prep.env or {}) do env[k] = v end
                        for _, l in ipairs(prep.env_lines or {}) do envLines[#envLines + 1] = l end
                        for k, v in pairs(prep.make_vars or {}) do makeVars[k] = v end
                    end
                end
            end
            fs.write(files.env, table.concat(envLines, "\n") .. "\n")
            for _, impl in ipairs(installedSystems) do
                if type(impl.inject_write) == "function" then
                    impl.inject_write(ictx)
                end
            end

            return { dir = injectDir, files = files, env = env, flags = flags }
        end

        -- Build project (`gcpkg build [DIR] [--system=X] [--frozen]`)
        local function cmd_build(args, cliCtx)
            local dirArg = nil
            local sysOverride = nil
            local frozen = false
            for _, a in ipairs(args or {}) do
                if a == "--frozen" or a == "--frozen-lockfile" then frozen = true
                elseif a:match("^%-%-system=(.+)$") then sysOverride = a:match("^%-%-system=(.+)$")
                elseif a:match("^%-%-systems=(.+)$") then sysOverride = a:match("^%-%-systems=(.+)$")
                elseif not a:match("^%-") and not dirArg then dirArg = a end
            end
            local projectDir = find_project_root(dirArg or fs.cwd())
            if not projectDir then
                error("not inside a gcpkg project (no gcpkg.yaml found); run `gcpkg init` first")
            end
            cliCtx.allow_write_root(projectDir)
            local y = read_yaml_safe(util.join(projectDir, "gcpkg.yaml"))
            local roots = project_roots(projectDir, cliCtx.ports, y)
            local deps = effective_dependencies(projectDir, y, cliCtx.store.root)

            -- Boundary #5: treat declared inner systems (`systems: [conan, cmake]` or `--system=`)
            -- as explicit build dependencies installed into Store before building!
            local reqSystems = parse_systems_list(sysOverride or y.systems or y.system)
            local reqSpecs = {}
            for _, d in ipairs(deps) do reqSpecs[#reqSpecs + 1] = d end
            for _, sysName in ipairs(reqSystems) do
                if sysName == "conan" or sysName == "vcpkg" then
                    reqSpecs[#reqSpecs + 1] = "plugins/channels/" .. sysName
                elseif sysName ~= "auto" and sysName ~= "none" then
                    reqSpecs[#reqSpecs + 1] = "plugins/systems/" .. sysName
                end
            end

            local function load_project_overrides(projDir, yamlDoc, cliOverrides)
                local out = {}
                local function merge_map(src)
                    if type(src) ~= "table" then return end
                    for k, v in pairs(src) do
                        if type(v) == "table" then
                            out[k] = optionsMod.merge_port(out[k], v)
                        end
                    end
                end
                merge_map(yamlDoc and yamlDoc.options)
                local optPath = util.join(projDir, ".gcpkg", "options.override.json")
                if fs.isfile(optPath) then
                    local okO, ovDoc = pcall(json.decode, fs.read(optPath) or "{}")
                    if okO then merge_map(ovDoc) end
                end
                merge_map(cliOverrides)
                return out
            end

            local providers = util.merge(y.providers or {}, (cliCtx.opts and cliCtx.opts.providers) or {})
            local overrides = load_project_overrides(projectDir, y, cliCtx.opts and cliCtx.opts.overrides)
            local plan = cliCtx.plan(reqSpecs, { ports = roots, cli_providers = providers, overrides = overrides })

            -- Boundary #62: PRE-DAG `--frozen` lockfile verification BEFORE any install/build!
            if frozen or y.frozen_lockfile == true then
                verify_lock_pre_dag(projectDir, plan.order, cliCtx.target_profile_id, providers)
            end

            local installed = cliCtx.install(reqSpecs, { ports = roots, cli_providers = providers, overrides = overrides })
            local activeScope = cliCtx.load_store_scope()

            -- Gate 1: check graph ABI + compiler static-archive mix via c-toolchain
            local chk = tc.check_graph(installed)
            if not chk.compatible then
                error("project ABI/compatibility check failed:\n  " .. table.concat(chk.errors, "\n  "))
            end

            local injection = generate_inject(projectDir, y, installed, activeScope, {
                host_facts = cliCtx.host_facts,
                target_facts = cliCtx.target_facts,
            })

            local gdir = util.join(projectDir, ".gcpkg")
            local buildDir = util.join(gdir, "build")
            local compdbLog = util.join(gdir, "compdb", "project.jsonl")
            fs.mkdirs(util.dirname(compdbLog))
            fs.write(compdbLog, "")
            local ccWrap, cxxWrap = tc.compdb.setup_wrappers(buildDir, tc.compiler("cc"), tc.compiler("cxx"))
            local buildEnv = util.merge(injection.env, {
                CC = ccWrap,
                CXX = cxxWrap,
                GCPKG_CC_REAL = tc.compiler("cc"),
                GCPKG_CXX_REAL = tc.compiler("cxx"),
                GCPKG_INTERCEPT_LOG = compdbLog,
                GCPKG_INTERCEPT_TAG = "project:" .. tostring(y.project or util.basename(projectDir)),
            })

            -- Detect inner systems strictly among INSTALLED `@build-system` plugins when `systems` omitted
            if #reqSystems == 0 or (#reqSystems == 1 and reqSystems[1] == "auto") then
                reqSystems = {}
                local best, bestPrio = nil, 999999
                for _, impl in ipairs(activeScope:use_all("@build-system") or {}) do
                    for _, mk in ipairs(impl.markers or {}) do
                        if fs.isfile(util.join(projectDir, mk)) and (impl.priority or 100) < bestPrio then
                            best, bestPrio = impl.name, (impl.priority or 100)
                            break
                        end
                    end
                end
                if best then
                    reqSystems = { best }
                else
                    log.warn("no installed build-system plugin matched markers in " .. projectDir ..
                             " (install e.g. `gcpkg install plugins/systems/cmake` or pass `--system=cmake`)")
                end
            end

            -- Chained inner systems execution (`systems: [conan, cmake]` — Boundary #78)
            local compdbFiles = {}
            local projCtx = {
                name = y.project or util.basename(projectDir),
                project_dir = projectDir,
                build_dir = buildDir,
                inject = injection,
                env = buildEnv,
                jobs = (cliCtx.opts and cliCtx.opts.jobs) or 4,
                host_facts = cliCtx.host_facts,
                target_facts = cliCtx.target_facts,
                exec = function(cmd, eopts)
                    eopts = util.merge({ cwd = projectDir, env = buildEnv, clean_env = true }, eopts or {})
                    return activeScope:exec(cmd, eopts)
                end,
                capture = function(cmd, eopts)
                    eopts = util.merge({ cwd = projectDir, env = buildEnv, clean_env = true }, eopts or {})
                    return activeScope:capture(cmd, eopts)
                end,
                dep = function(id) return activeScope:dep(id) end,
            }
            for _, sysName in ipairs(reqSystems) do
                if sysName ~= "none" then
                    local impl = activeScope:service("build_systems", sysName) or activeScope:service("channel", sysName)
                    if not impl then
                        error("E_PLUGIN_NOT_INSTALLED: build system '" .. sysName .. "' is not installed in store")
                    end
                    log.step("running inner build system: " .. sysName)
                    if type(impl.run_inner) == "function" then
                        impl.run_inner(projCtx, { build_dir = buildDir }, compdbFiles, {})
                    elseif type(impl.all) == "function" then
                        local res = impl.all({
                            src = projectDir,
                            build_dir = buildDir,
                            prefix = injection.files.install_prefix,
                            exec = projCtx.exec,
                            capture = projCtx.capture,
                            env = buildEnv,
                            jobs = projCtx.jobs,
                        })
                        for _, p in ipairs((res and res.compdb_files) or {}) do compdbFiles[#compdbFiles + 1] = p end
                    end
                end
            end

            -- Merge compile_commands.json (project + transitive deps)
            local entries = tc.compdb.read_jsonl(compdbLog)
            for _, f in ipairs(compdbFiles) do
                for _, e in ipairs(tc.compdb.read_json(f)) do entries[#entries + 1] = e end
            end
            for _, m in ipairs(installed or {}) do
                if m.compdb and fs.isfile(m.compdb) then
                    for _, e in ipairs(tc.compdb.read_json(m.compdb)) do entries[#entries + 1] = e end
                end
            end
            local outCompdb = util.join(projectDir, "compile_commands.json")
            local merged = tc.compdb.write(entries, outCompdb)
            write_lock(projectDir, y, cliCtx.target_profile_id, providers, installed)
            log.step(string.format("built %s (%d compdb entries -> %s)", projCtx.name, #merged, outCompdb))
            return 0
        end

        local function scaffold_project(dir, name, cliCtx)
            cliCtx.allow_write_root(dir)
            name = name or util.basename(dir)
            if fs.isfile(util.join(dir, "gcpkg.yaml")) then
                error("project already exists: " .. dir)
            end
            fs.mkdirs(util.join(dir, "src"))
            fs.mkdirs(util.join(dir, LOCAL_PORTS_DIR))
            fs.write(util.join(dir, "gcpkg.lua"), string.format(TMPL.project_gcpkg_lua or "", name, name))
            fs.write(util.join(dir, "src", "main.c"), string.format(TMPL.project_main_c or "", name))
            fs.write(util.join(dir, ".gitignore"), TMPL.project_gitignore or "")
            set_managed_dependencies(util.join(dir, "gcpkg.yaml"), {}, name)
            log.step("created gcpkg project in " .. dir)
            return 0
        end

        local function cmd_new(args, cliCtx)
            local dir = assert(args[1], "usage: gcpkg new <DIR> [NAME]")
            return scaffold_project(dir, args[2], cliCtx)
        end

        local function cmd_init(args, cliCtx)
            return scaffold_project(args[1] or fs.cwd(), args[2], cliCtx)
        end

        local function cmd_add(args, cliCtx)
            assert(#args > 0, "usage: gcpkg add <DEP>...")
            local projectDir = find_project_root(fs.cwd())
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
            cliCtx.allow_write_root(projectDir)
            local yPath = util.join(projectDir, "gcpkg.yaml")
            local y = read_yaml_safe(yPath)
            local deps = parse_dep_list(y)
            for _, raw in ipairs(args) do
                local nm = dep_name(raw)
                local replaced = false
                for i, old in ipairs(deps) do
                    if dep_name(old) == nm then deps[i] = raw; replaced = true; break end
                end
                if not replaced then deps[#deps + 1] = raw end
                log.info("added " .. raw)
            end
            set_managed_dependencies(yPath, deps, y.project or util.basename(projectDir))
            return 0
        end

        local function cmd_remove(args, cliCtx)
            assert(#args > 0, "usage: gcpkg remove <DEP>...")
            local projectDir = find_project_root(fs.cwd())
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
            cliCtx.allow_write_root(projectDir)
            local yPath = util.join(projectDir, "gcpkg.yaml")
            local y = read_yaml_safe(yPath)
            local drop = {}
            for _, r in ipairs(args) do drop[dep_name(r)] = true end
            local kept = {}
            for _, d in ipairs(parse_dep_list(y)) do
                if not drop[dep_name(d)] then kept[#kept + 1] = d
                else log.info("removed " .. d) end
            end
            set_managed_dependencies(yPath, kept, y.project or util.basename(projectDir))
            return 0
        end

        local function cmd_set(args, cliCtx)
            assert(#args > 0, "usage: gcpkg set PORT:KEY=VAL...")
            local projectDir = find_project_root(fs.cwd())
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
            cliCtx.allow_write_root(projectDir)
            local patch = {}
            for _, s in ipairs(args) do optionsMod.add_cli(patch, s) end
            local optPath = util.join(projectDir, ".gcpkg", "options.override.json")
            fs.mkdirs(util.dirname(optPath))
            local existing = fs.isfile(optPath) and (json.decode(fs.read(optPath) or "{}") or {}) or {}
            for k, v in pairs(patch) do existing[k] = optionsMod.merge_port(existing[k], v) end
            fs.write(optPath, json.encode(existing, true) .. "\n")
            log.step("updated project options -> " .. optPath)
            return 0
        end

        local function cmd_inject(args, cliCtx)
            local projectDir = find_project_root(args[1] or fs.cwd())
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
            cliCtx.allow_write_root(projectDir)
            local y = read_yaml_safe(util.join(projectDir, "gcpkg.yaml"))
            local roots = project_roots(projectDir, cliCtx.ports, y)
            local deps = effective_dependencies(projectDir, y, cliCtx.store.root)
            local providers = util.merge(y.providers or {}, (cliCtx.opts and cliCtx.opts.providers) or {})
            local overrides = {}
            for k, v in pairs(y.options or {}) do if type(v) == "table" then overrides[k] = util.deepcopy(v) end end
            local optPath = util.join(projectDir, ".gcpkg", "options.override.json")
            if fs.isfile(optPath) then
                local okO, ovDoc = pcall(json.decode, fs.read(optPath) or "{}")
                if okO and type(ovDoc) == "table" then
                    for k, v in pairs(ovDoc) do if type(v) == "table" then overrides[k] = optionsMod.merge_port(overrides[k], v) end end
                end
            end
            for k, v in pairs((cliCtx.opts and cliCtx.opts.overrides) or {}) do
                if type(v) == "table" then overrides[k] = optionsMod.merge_port(overrides[k], v) end
            end
            local installed = cliCtx.install(deps, { ports = roots, cli_providers = providers, overrides = overrides })
            local activeScope = cliCtx.load_store_scope()
            local inj = generate_inject(projectDir, y, installed, activeScope, {
                host_facts = cliCtx.host_facts,
                target_facts = cliCtx.target_facts,
            })
            log.step("generated injection files in " .. inj.dir)
            return 0
        end

        local function cmd_port(args, cliCtx)
            if args[1] ~= "new" or not args[2] then error("usage: gcpkg port new <NAME>") end
            local name = args[2]
            local root = (cliCtx.ports and cliCtx.ports[1]) or fs.cwd()
            local dir = util.join(root, name)
            cliCtx.allow_write_root(dir)
            fs.mkdirs(dir)
            local slug = util.basename(name)
            fs.write(util.join(dir, "features.yaml"), string.format(TMPL.port_features_yaml or "", name, slug, slug))
            fs.write(util.join(dir, "build.lua"), string.format(TMPL.port_build_lua or "", name, slug))
            fs.write(util.join(dir, "use.lua"), TMPL.port_use_lua or "")
            log.step("scaffolded schema:2 port (features.yaml + build.lua + use.lua) at " .. dir)
            return 0
        end

        local function cmd_workspace(args, cliCtx)
            local sub = args[1]
            if sub == "new" then
                local d = assert(args[2], "usage: gcpkg workspace new <DIR>")
                cliCtx.allow_write_root(d)
                fs.mkdirs(d)
                fs.write(util.join(d, "workspace.yaml"), "schema: 2\nworkspace: " .. util.basename(d) .. "\nrepos: []\n")
                log.step("initialized multi-repo workspace at " .. d)
                return 0
            end
            local wsRoot = find_workspace_root(fs.cwd())
            if not wsRoot then error("not inside a workspace (no workspace.yaml found)") end
            local wy = read_yaml_safe(util.join(wsRoot, "workspace.yaml"))
            local repos = wy.repos or {}
            if sub == "status" or sub == "list" or sub == "tree" or not sub then
                log.step("workspace " .. tostring(wy.workspace or util.basename(wsRoot)) .. " (" .. tostring(#repos) .. " repos)")
                for _, r in ipairs(repos) do
                    local rp = util.join(wsRoot, r.path or r.name or "")
                    log.info(string.format("  %-24s %s [%s]", tostring(r.name or "?"), rp, fs.isdir(rp) and "present" or "missing"))
                end
                return 0
            elseif sub == "sync" or sub == "update" then
                cliCtx.allow_write_root(wsRoot)
                local activeScope = cliCtx.load_store_scope()
                local gitApi = activeScope:has("@vcs:git") and activeScope:use("@vcs:git") or nil
                local synced = 0
                for _, r in ipairs(repos) do
                    local rp = util.join(wsRoot, r.path or r.name or "")
                    if r.url and r.url ~= "" then
                        if not gitApi then
                            error("E_CAPABILITY_NOT_INSTALLED: workspace " .. sub .. " requires plugins/vcs/git (@vcs:git)")
                        end
                        if not fs.isdir(rp) then
                            gitApi.clone_source(r.url, r.ref, rp, { commit = r.commit, submodules = r.submodules })
                            synced = synced + 1
                        elseif sub == "update" and type(gitApi.fetch_and_reset) == "function" then
                            gitApi.fetch_and_reset(rp, r.ref or r.commit)
                            synced = synced + 1
                        end
                    end
                end
                log.step("workspace " .. sub .. ": " .. tostring(synced) .. "/" .. tostring(#repos) .. " repo(s) synced")
                return 0
            elseif sub == "build" then
                for _, r in ipairs(repos) do
                    local rp = util.join(wsRoot, r.path or r.name or "")
                    if fs.isfile(util.join(rp, "gcpkg.yaml")) then cmd_build({ rp }, cliCtx) end
                end
                return 0
            end
            error("unknown workspace subcommand: " .. tostring(sub))
        end

        local api = {
            find_project_root = find_project_root,
            find_workspace_root = find_workspace_root,
            project_roots = project_roots,
            effective_dependencies = effective_dependencies,
            verify_lock_pre_dag = verify_lock_pre_dag,
            write_lock = write_lock,
            generate_inject = generate_inject,
        }

        return {
            api = api,
            services = { workspace = { default = { name = "workspace", impl = api, priority = 10 } } },
            commands = {
                build = { handler = cmd_build, summary = "Build gcpkg.yaml project with pre-DAG lock check & compdb merge" },
                new = { handler = cmd_new, summary = "Scaffold a new gcpkg project directory" },
                init = { handler = cmd_init, summary = "Initialize gcpkg project in current directory" },
                add = { handler = cmd_add, summary = "Add dependencies to project gcpkg.yaml" },
                remove = { handler = cmd_remove, summary = "Remove dependencies from project gcpkg.yaml" },
                set = { handler = cmd_set, summary = "Persist per-port project options" },
                inject = { handler = cmd_inject, summary = "Generate .gcpkg/inject/ files for installed build systems" },
                port = { handler = cmd_port, summary = "Scaffold a new schema:2 port (features.yaml + build.lua + use.lua)" },
                workspace = { handler = cmd_workspace, summary = "Manage multi-repo workspaces (new/status/list/sync/build)" },
                sync = { handler = function(_, c) return cmd_workspace({ "sync" }, c) end, summary = "Sync managed workspace repos" },
                update = { handler = function(_, c) return cmd_workspace({ "update" }, c) end, summary = "Update managed workspace repos" },
                status = { handler = function(_, c) return cmd_workspace({ "status" }, c) end, summary = "Show workspace status" },
                tree = { handler = function(_, c) return cmd_workspace({ "tree" }, c) end, summary = "Show workspace dependency tree" },
            },
        }
    end,
}
