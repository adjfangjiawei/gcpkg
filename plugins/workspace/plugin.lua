-- Isomorphic Nested Workspace & Two-Phase Dependency-Graph Meta-Build Plugin (`plugins/workspace`)
-- (Boundaries #4, #5, #62, #78, #88 / AC-145 & AC-146).
--
-- Architectural guarantees:
--   - Workspaces (`workspace.yaml` / `gcpkg.yaml`) nest recursively to arbitrary depth and are
--     structurally isomorphic to `port` (orthogonal `build_dependencies` / `consume_dependencies` /
--     `runtime_dependencies` with `visibility: private|public`, `features:`, `modes:`, `options:`,
--     `providers:`, `targets:`, and full `install` capability to `--prefix` or `--store`).
--   - Phase 1 (`gcpkg configure` / `gcpkg workspace configure`, ZERO compilation):
--     solves the Unified Workspace x Port DAG, verifies pre-DAG `gcpkg.lock` under `--frozen`,
--     installs external Store deps + toolchain + `@build-generator:<gen>`, and emits
--     `<build_dir>/build.ninja`, configure-time `<root>/compile_commands.json`, `.clangd`,
--     `<build_dir>/gcpkg-graph.json`, and `.gcpkg/inject/`.
--   - Phase 2 (`gcpkg build` / `ninja -C <build_dir>` / `gcpkg workspace install`):
--     executes incremental builds from generated `build.ninja` (or legacy chained inner systems
--     when no native `targets:`/`workspaces:` exist) and preserves full `install` capability.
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

local function norm_path(p)
    local s = tostring(p or ""):gsub("\\", "/"):gsub("/+", "/")
    local drive = s:match("^([A-Za-z]:)/")
    local isAbs = (s:sub(1, 1) == "/")
    local rest = drive and s:sub(4) or (isAbs and s:sub(2) or s)
    local segs = {}
    for seg in rest:gmatch("[^/]+") do
        if seg == ".." then
            if #segs > 0 and segs[#segs] ~= ".." then
                segs[#segs] = nil
            elseif not isAbs and not drive then
                segs[#segs + 1] = ".."
            end
        elseif seg ~= "." and seg ~= "" then
            segs[#segs + 1] = seg
        end
    end
    local out
    if drive then
        out = drive .. "/" .. table.concat(segs, "/")
    elseif isAbs then
        out = "/" .. table.concat(segs, "/")
    else
        out = table.concat(segs, "/")
    end
    if #out > 1 and out:sub(-1) == "/" and not out:match("^[A-Za-z]:/$") then
        out = out:sub(1, -2)
    end
    return out
end

local function is_within(childPath, rootPath)
    local c = norm_path(childPath)
    local r = norm_path(rootPath)
    if util.path_sep() == ";" then c = c:lower(); r = r:lower() end
    return c == r or util.startswith(c, r .. "/")
end

local function rel_from(childPath, rootPath)
    local c = norm_path(childPath)
    local r = norm_path(rootPath)
    if c == r then return "." end
    if util.startswith(c, r .. "/") then return c:sub(#r + 2) end
    return c
end

local function dep_name(spec)
    local s = type(spec) == "table" and tostring(spec.id or spec.port or spec.name or spec[1] or "") or tostring(spec or "")
    if s:find(":", 1, true) then return s end
    return (s:gsub("%[.-%]", ""):gsub("@.*$", ""))
end

local function parse_dep_list(y)
    local d = (type(y) == "table") and y.dependencies or nil
    local out = {}
    if type(d) == "table" then
        if d[1] ~= nil then
            for _, item in ipairs(d) do out[#out + 1] = item end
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

local function normalize_dep_edge(raw, defaultUsage)
    if type(raw) == "string" then
        return {
            raw = raw,
            id = raw,
            usage = defaultUsage or "consume",
            visibility = "private",
        }
    elseif type(raw) == "table" then
        local id = tostring(raw.id or raw.target or raw.workspace or raw.port or raw.name or raw[1] or "")
        return {
            raw = id,
            id = id,
            usage = tostring(raw.usage or defaultUsage or "consume"),
            visibility = (tostring(raw.visibility or "private"):lower() == "public") and "public" or "private",
            profile = raw.profile,
            output = raw.output,
            alias = raw.as or raw.alias,
        }
    end
    return nil
end

local function collect_orthogonal_edges(doc)
    local edges = {}
    if type(doc) ~= "table" then return edges end
    local function push_list(list, usage)
        if type(list) ~= "table" then return end
        for _, item in ipairs(list) do
            local e = normalize_dep_edge(item, usage)
            if e and e.id ~= "" then edges[#edges + 1] = e end
        end
    end
    push_list(doc.build_dependencies, "build")
    push_list(doc.consume_dependencies, "consume")
    push_list(doc.runtime_dependencies, "runtime")
    push_list(doc.deps, "consume")
    for _, item in ipairs(parse_dep_list(doc)) do
        local e = normalize_dep_edge(item, "consume")
        if e and e.id ~= "" then edges[#edges + 1] = e end
    end
    return edges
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

local function to_string_list(v)
    if type(v) == "string" and v ~= "" then return { v } end
    if type(v) ~= "table" then return {} end
    local out = {}
    for _, item in ipairs(v) do
        if type(item) == "string" and item ~= "" then out[#out + 1] = item end
    end
    return out
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local tmplPath = util.join(manifest.prefix, "share", "gcpkg", "templates.yaml")
        local TMPL = fs.isfile(tmplPath) and (yaml.parse(fs.read(tmplPath) or "") or {}) or {}
        local tc = scope:use(TMPL.c_toolchain_port or "plugins/toolchain/c-toolchain")
        local recipe = scope:use(TMPL.recipe_port or "plugins/recipe")
        local optionsMod = recipe.options
        local isWin = (util.path_sep() == ";")

        local DEP_START = TMPL.dep_start
        local DEP_END = TMPL.dep_end
        local LOCAL_PORTS_DIR = TMPL.local_ports_dir
        local DEFAULT_GEN = TMPL.default_generator
        local DEFAULT_BUILD_SUB = TMPL.default_build_subdir
        local DEFAULT_INSTALL_SUB = TMPL.default_install_subdir
        local MANIFEST_NAMES = TMPL.manifest_filenames or { "workspace.yaml", "gcpkg.yaml" }
        local GEN_CAP_PREFIX = TMPL.generator_capability_prefix or "@build-generator:"
        local GEN_PORTS = TMPL.default_generator_ports or {}

        local function gcpkg_home()
            return safe_getenv("GCPKG_HOME")
                or util.join(safe_getenv("HOME") or safe_getenv("USERPROFILE") or fs.cwd(), ".gcpkg")
        end

        local function find_manifest_in_dir(dir)
            for _, fname in ipairs(MANIFEST_NAMES) do
                local p = util.join(dir, fname)
                if fs.isfile(p) then return p, fname end
            end
            return nil, nil
        end

        local function find_project_root(startDir)
            local dir = norm_path(startDir or fs.cwd())
            for _ = 1, 16 do
                if find_manifest_in_dir(dir) then return dir end
                local parent = util.dirname(dir)
                if parent == dir then break end
                dir = parent
            end
            return nil
        end

        local function find_workspace_root(startDir)
            local dir = norm_path(startDir or fs.cwd())
            local outermost = nil
            for _ = 1, 16 do
                if find_manifest_in_dir(dir) then outermost = dir end
                local parent = util.dirname(dir)
                if parent == dir then break end
                dir = parent
            end
            return outermost
        end

        local function read_yaml_safe(p)
            if not p or not fs.isfile(p) then return {} end
            local ok, v = pcall(yaml.parse, fs.read(p) or "")
            return (ok and type(v) == "table") and v or {}
        end

        -----------------------------------------------------------------------
        -- 1. Recursive Isomorphic Nested Workspace Loader (Boundary #88 / AC-145)
        -----------------------------------------------------------------------
        local function load_workspace_tree(rootDir, opts)
            opts = opts or {}
            local rootAbs = norm_path(util.isabs(rootDir) and rootDir or util.join(fs.cwd(), rootDir))
            local rootManifest = find_manifest_in_dir(rootAbs)
            if not rootManifest then
                error("E_WORKSPACE_INVALID_MEMBER: no workspace.yaml or gcpkg.yaml found in '" .. rootAbs .. "'")
            end

            local nodesByDir = {}
            local nodesById = {}
            local order = {}
            local inStack = {}
            local stackList = {}
            local seenTargetIds = {}

            local function merge_inherited(parentInh, doc)
                local out = {
                    options = util.deepcopy((parentInh and parentInh.options) or {}),
                    providers = util.deepcopy((parentInh and parentInh.providers) or {}),
                    defines = util.deepcopy((parentInh and parentInh.defines) or {}),
                    compile_flags = util.deepcopy((parentInh and parentInh.compile_flags) or {}),
                    link_flags = util.deepcopy((parentInh and parentInh.link_flags) or {}),
                    generator = (parentInh and parentInh.generator) or DEFAULT_GEN,
                }
                if type(doc.options) == "table" then
                    for k, v in pairs(doc.options) do
                        if type(v) == "table" then
                            out.options[k] = optionsMod.merge_port(out.options[k], v)
                        else
                            out.options[k] = v
                        end
                    end
                end
                if type(doc.providers) == "table" then
                    for k, v in pairs(doc.providers) do out.providers[k] = v end
                end
                for _, d in ipairs(to_string_list(doc.defines)) do out.defines[#out.defines + 1] = d end
                for _, f in ipairs(to_string_list(doc.compile_flags)) do out.compile_flags[#out.compile_flags + 1] = f end
                for _, f in ipairs(to_string_list(doc.link_flags)) do out.link_flags[#out.link_flags + 1] = f end
                if type(doc.generator) == "string" and doc.generator ~= "" then
                    out.generator = doc.generator
                end
                out.defines = util.uniq(out.defines)
                out.compile_flags = util.uniq(out.compile_flags)
                out.link_flags = util.uniq(out.link_flags)
                return out
            end

            local function normalize_targets(wsId, wsDir, doc, inherited)
                local rawTargets = doc.targets
                local list = {}
                if type(rawTargets) ~= "table" then return list end
                local items = {}
                if rawTargets[1] ~= nil then
                    for _, t in ipairs(rawTargets) do
                        if type(t) == "table" then items[#items + 1] = t end
                    end
                else
                    for _, tName in ipairs(util.keys(rawTargets)) do
                        local t = rawTargets[tName]
                        if type(t) == "table" then
                            local copy = util.deepcopy(t)
                            copy.name = copy.name or tName
                            items[#items + 1] = copy
                        end
                    end
                end
                for _, rawT in ipairs(items) do
                    local tName = tostring(rawT.name or rawT.id or util.basename(wsDir))
                    local canonicalId = tostring(rawT.id or ((wsId == "." and tName) or (wsId .. ":" .. tName)))
                    if seenTargetIds[canonicalId] then
                        error("E_WORKSPACE_DUPLICATE_TARGET: duplicate canonical target ID '" .. canonicalId
                              .. "' in '" .. wsDir .. "' (already declared in '" .. tostring(seenTargetIds[canonicalId]) .. "')")
                    end
                    seenTargetIds[canonicalId] = wsDir

                    local function resolve_dirs(rawList)
                        local out = {}
                        for _, inc in ipairs(to_string_list(rawList)) do
                            out[#out + 1] = util.isabs(inc) and norm_path(inc) or norm_path(util.join(wsDir, inc))
                        end
                        return util.uniq(out)
                    end

                    local pubIncs = resolve_dirs(rawT.public_includes or rawT.includes)
                    local privIncs = resolve_dirs(rawT.private_includes)
                    local pubDefs = util.uniq(to_string_list(rawT.public_defines or rawT.defines))
                    local privDefs = util.uniq(to_string_list(rawT.private_defines))
                    local pubCFlags = util.uniq(to_string_list(rawT.public_compile_flags))
                    local privCFlags = util.uniq(util.concat(inherited.compile_flags or {}, to_string_list(rawT.compile_flags)))
                    local pubLFlags = util.uniq(to_string_list(rawT.public_link_flags))
                    local privLFlags = util.uniq(util.concat(inherited.link_flags or {}, to_string_list(rawT.link_flags)))

                    local instHdrs = {}
                    for _, h in ipairs(rawT.install_headers or {}) do
                        if type(h) == "string" then
                            instHdrs[#instHdrs + 1] = {
                                src = util.isabs(h) and norm_path(h) or norm_path(util.join(wsDir, h)),
                                rel = util.basename(h),
                            }
                        elseif type(h) == "table" and h.src then
                            instHdrs[#instHdrs + 1] = {
                                src = util.isabs(h.src) and norm_path(h.src) or norm_path(util.join(wsDir, h.src)),
                                rel = h.rel or util.basename(h.src),
                            }
                        end
                    end

                    list[#list + 1] = {
                        id = canonicalId,
                        name = tName,
                        output_name = rawT.output_name or tName,
                        workspace = wsId,
                        dir = wsDir,
                        kind = tostring(rawT.kind or rawT.type or "static_lib"),
                        sources = to_string_list(rawT.sources),
                        inputs = to_string_list(rawT.inputs),
                        output = rawT.output,
                        command = rawT.command,
                        std = rawT.std,
                        pic = rawT.pic,
                        cxx = rawT.cxx,
                        install = (rawT.install ~= false),
                        public_includes = pubIncs,
                        private_includes = privIncs,
                        public_defines = pubDefs,
                        private_defines = util.uniq(util.concat(inherited.defines or {}, privDefs)),
                        public_compile_flags = pubCFlags,
                        private_compile_flags = privCFlags,
                        public_link_flags = pubLFlags,
                        private_link_flags = privLFlags,
                        libs = to_string_list(rawT.libs),
                        rpaths = to_string_list(rawT.rpaths),
                        install_headers = instHdrs,
                        edges = collect_orthogonal_edges(rawT),
                    }
                end
                return list
            end

            local function visit(dirAbs, parentInh, depth)
                local canon = norm_path(dirAbs)
                if inStack[canon] then
                    local chain = util.deepcopy(stackList)
                    chain[#chain + 1] = canon
                    error("E_WORKSPACE_CYCLE: cyclic nested workspace reference detected: " .. table.concat(chain, " -> "))
                end
                if nodesByDir[canon] then
                    return nodesByDir[canon]
                end
                if not is_within(canon, rootAbs) and opts.allow_outside_members ~= true then
                    error("E_WORKSPACE_INVALID_MEMBER: member path escapes workspace root: " .. canon)
                end
                local mPath, mName = find_manifest_in_dir(canon)
                if not mPath then
                    error("E_WORKSPACE_INVALID_MEMBER: nested workspace member missing workspace.yaml/gcpkg.yaml: " .. canon)
                end

                inStack[canon] = true
                stackList[#stackList + 1] = canon

                local doc = read_yaml_safe(mPath)
                local wsRel = rel_from(canon, rootAbs)
                local wsName = tostring(doc.workspace or doc.project or doc.port or util.basename(canon))
                local wsId = (wsRel == ".") and "." or wsRel
                local inherited = merge_inherited(parentInh, doc)
                local wsEdges = collect_orthogonal_edges(doc)
                local targets = normalize_targets(wsId, canon, doc, inherited)

                local node = {
                    id = wsId,
                    name = wsName,
                    version = tostring(doc.version or "0.1.0"),
                    dir = canon,
                    manifest_path = mPath,
                    manifest_name = mName,
                    depth = depth,
                    doc = doc,
                    inherited = inherited,
                    edges = wsEdges,
                    targets = targets,
                    children = {},
                    repos = doc.repos or {},
                }
                nodesByDir[canon] = node
                nodesById[wsId] = node
                if wsName ~= "" and not nodesById[wsName] then
                    nodesById[wsName] = node
                end

                -- Discover nested child workspaces from `workspaces:`, `members:`, and local `repos:`
                local childSpecs = {}
                for _, field in ipairs({ "workspaces", "members" }) do
                    local rawList = doc[field]
                    if type(rawList) == "table" then
                        for _, item in ipairs(rawList) do
                            if type(item) == "string" then
                                childSpecs[#childSpecs + 1] = { path = item, optional = false }
                            elseif type(item) == "table" and (item.path or item.dir or item.name) then
                                childSpecs[#childSpecs + 1] = {
                                    path = tostring(item.path or item.dir or item.name),
                                    optional = (item.optional == true),
                                }
                            end
                        end
                    end
                end
                if type(doc.repos) == "table" then
                    for _, r in ipairs(doc.repos) do
                        if type(r) == "table" and (r.path or r.name) then
                            local rp = norm_path(util.join(canon, tostring(r.path or r.name)))
                            if find_manifest_in_dir(rp) then
                                childSpecs[#childSpecs + 1] = { path = tostring(r.path or r.name), optional = true }
                            end
                        end
                    end
                end

                local seenChild = {}
                for _, cs in ipairs(childSpecs) do
                    local childAbs = util.isabs(cs.path) and norm_path(cs.path) or norm_path(util.join(canon, cs.path))
                    if not seenChild[childAbs] then
                        seenChild[childAbs] = true
                        if cs.optional and not find_manifest_in_dir(childAbs) then
                            -- optional un-synced repo skipped
                        else
                            local childNode = visit(childAbs, inherited, depth + 1)
                            node.children[#node.children + 1] = childNode.id
                        end
                    end
                end

                stackList[#stackList] = nil
                inStack[canon] = nil
                order[#order + 1] = node
                return node
            end

            local rootNode = visit(rootAbs, nil, 0)
            local allTargets = {}
            local targetsById = {}
            local targetsByShort = {}
            for _, wsNode in ipairs(order) do
                for _, t in ipairs(wsNode.targets) do
                    allTargets[#allTargets + 1] = t
                    targetsById[t.id] = t
                    targetsByShort[t.name] = targetsByShort[t.name] or {}
                    targetsByShort[t.name][#targetsByShort[t.name] + 1] = t
                end
            end

            return {
                root_dir = rootAbs,
                root = rootNode,
                nodes_by_dir = nodesByDir,
                nodes_by_id = nodesById,
                order = order, -- post-order (children before parents)
                targets = allTargets,
                targets_by_id = targetsById,
                targets_by_short = targetsByShort,
                has_native_graph = (#allTargets > 0 or #order > 1),
            }
        end

        -- Resolve whether a dependency edge refers to an internal nested workspace/target OR an external Store port!
        local function resolve_internal_targets(wsTree, ownerWs, refStr)
            local raw = tostring(refStr or "")
            if raw == "" then return nil end
            local cleaned = raw:gsub("^ws:", "")
            -- 1. Direct canonical target ID match (`libs/core/math:math` or `math`)
            if wsTree.targets_by_id[cleaned] then
                return { wsTree.targets_by_id[cleaned] }
            end
            -- 2. Target inside same workspace (`:target` or `target`)
            if ownerWs then
                local localKey = (ownerWs.id == ".") and cleaned:gsub("^:", "") or (ownerWs.id .. ":" .. cleaned:gsub("^:", ""))
                if wsTree.targets_by_id[localKey] then
                    return { wsTree.targets_by_id[localKey] }
                end
            end
            -- 3. Relative workspace path (`../math` or `../math:math`)
            if ownerWs and (cleaned:sub(1, 2) == "./" or cleaned:sub(1, 3) == "../") then
                local pathPart, tPart = cleaned:match("^([^:]+):(.+)$")
                local relDir = pathPart or cleaned
                local absDir = norm_path(util.join(ownerWs.dir, relDir))
                local wsNode = wsTree.nodes_by_dir[absDir]
                if wsNode then
                    if tPart then
                        local tid = (wsNode.id == ".") and tPart or (wsNode.id .. ":" .. tPart)
                        if wsTree.targets_by_id[tid] then return { wsTree.targets_by_id[tid] } end
                    elseif #wsNode.targets > 0 then
                        return wsNode.targets
                    end
                end
            end
            -- 4. Workspace ID or name match -> all targets exported by that nested workspace
            local wsNode = wsTree.nodes_by_id[cleaned]
            if wsNode and #wsNode.targets > 0 then
                return wsNode.targets
            end
            -- 5. Unambiguous short target name (ONLY if prefixed with `ws:` or no `/` and not starting with `@`)
            if raw:sub(1, 3) == "ws:" or (not cleaned:find("/", 1, true) and cleaned:sub(1, 1) ~= "@") then
                local cands = wsTree.targets_by_short[cleaned]
                if cands and #cands == 1 then return cands end
            end
            return nil
        end

        local function collect_external_requests(wsTree)
            local reqs, seen = {}, {}
            local function push(spec)
                local nm = dep_name(spec)
                if nm ~= "" and not seen[nm] then
                    seen[nm] = true
                    reqs[#reqs + 1] = spec
                end
            end
            for _, wsNode in ipairs(wsTree.order) do
                for _, edge in ipairs(wsNode.edges or {}) do
                    if not resolve_internal_targets(wsTree, wsNode, edge.id) then
                        push(edge.raw)
                    end
                end
                for _, t in ipairs(wsNode.targets or {}) do
                    for _, edge in ipairs(t.edges or {}) do
                        if not resolve_internal_targets(wsTree, wsNode, edge.id) then
                            push(edge.raw)
                        end
                    end
                end
            end
            return reqs
        end

        local function match_external_manifest(manifests, refStr)
            local nm = dep_name(refStr)
            for _, m in ipairs(manifests or {}) do
                if m.name == nm or m.rel_id == nm or m.key == nm or util.endswith(tostring(m.name or ""), "/" .. nm) then
                    return m
                end
            end
            return nil
        end

        -----------------------------------------------------------------------
        -- 2. Unified Workspace x Port DAG Solver with Strict VisibilityClosure (AC-145/146)
        -----------------------------------------------------------------------
        local function solve_unified_dag(wsTree, externalManifests, opts)
            opts = opts or {}
            local buildDir = opts.build_dir or util.join(wsTree.root_dir, DEFAULT_BUILD_SUB)
            local installPrefix = opts.install_prefix or util.join(wsTree.root_dir, DEFAULT_INSTALL_SUB)

            -- Build adjacency for all internal targets
            local targetEdges = {} -- tid -> { internal = { {target, visibility, usage} }, external = { {manifest, visibility, usage} } }
            for _, wsNode in ipairs(wsTree.order) do
                for _, t in ipairs(wsNode.targets) do
                    local combined = util.concat(wsNode.edges or {}, t.edges or {})
                    local intList, extList = {}, {}
                    local seenInt, seenExt = {}, {}
                    for _, edge in ipairs(combined) do
                        local intTargets = resolve_internal_targets(wsTree, wsNode, edge.id)
                        if intTargets then
                            for _, dt in ipairs(intTargets) do
                                local prev = seenInt[dt.id]
                                if not prev then
                                    local rec = { target = dt, visibility = edge.visibility, usage = edge.usage }
                                    seenInt[dt.id] = rec
                                    intList[#intList + 1] = rec
                                elseif edge.visibility == "public" then
                                    prev.visibility = "public"
                                end
                            end
                        else
                            local em = match_external_manifest(externalManifests, edge.id)
                            if em and em.exports_link_artifacts ~= false and not em.plugin_entry then
                                local prev = seenExt[em.key]
                                if not prev then
                                    local rec = { manifest = em, visibility = edge.visibility, usage = edge.usage }
                                    seenExt[em.key] = rec
                                    extList[#extList + 1] = rec
                                elseif edge.visibility == "public" then
                                    prev.visibility = "public"
                                end
                            end
                        end
                    end
                    targetEdges[t.id] = { internal = intList, external = extList }
                end
            end

            -- Topological sort with strict cycle detection (`E_WORKSPACE_CYCLE`)
            local topoOrder = {}
            local state = {} -- nil=unvisited, 1=visiting, 2=done
            local pathStack = {}
            local function dfs(tid)
                if state[tid] == 2 then return end
                if state[tid] == 1 then
                    local cyc = util.deepcopy(pathStack)
                    cyc[#cyc + 1] = tid
                    error("E_WORKSPACE_CYCLE: cyclic target dependency detected: " .. table.concat(cyc, " -> "))
                end
                state[tid] = 1
                pathStack[#pathStack + 1] = tid
                local te = targetEdges[tid]
                if te then
                    for _, depRec in ipairs(te.internal) do
                        dfs(depRec.target.id)
                    end
                end
                pathStack[#pathStack] = nil
                state[tid] = 2
                topoOrder[#topoOrder + 1] = wsTree.targets_by_id[tid]
            end
            for _, t in ipairs(wsTree.targets) do dfs(t.id) end

            -- Compute per-target exported PUBLIC compile surface & transitive link closure
            local pubSurface = {} -- tid -> { includes, defines, compile_flags, link_flags, libdirs, libs }
            local linkClosure = {} -- tid -> ordered list of internal dep target IDs (consumers before providers!)
            local resolvedTargets = {}
            local resolvedById = {}

            for _, t in ipairs(topoOrder) do
                local te = targetEdges[t.id] or { internal = {}, external = {} }

                -- A. Public surface exported by `t` to its consumers:
                --    own `public_*` + transitive `public_*` ONLY across `visibility == "public"` edges!
                local expIncs = util.deepcopy(t.public_includes or {})
                local expDefs = util.deepcopy(t.public_defines or {})
                local expCFlags = util.deepcopy(t.public_compile_flags or {})
                local expLFlags = util.deepcopy(t.public_link_flags or {})
                local expLibDirs, expLibs = {}, {}

                -- B. Effective compile surface visible to `t` itself:
                --    own private + own public + ALL direct deps' exported public surface!
                local effIncs = util.concat(util.deepcopy(t.private_includes or {}), util.deepcopy(t.public_includes or {}))
                local effDefs = util.concat(util.deepcopy(t.private_defines or {}), util.deepcopy(t.public_defines or {}))
                local effCFlags = util.concat(util.deepcopy(t.private_compile_flags or {}), util.deepcopy(t.public_compile_flags or {}))
                local effLFlags = util.concat(util.deepcopy(t.private_link_flags or {}), util.deepcopy(t.public_link_flags or {}))
                local effLibDirs = {}
                local effLibs = util.deepcopy(t.libs or {})
                local effDepTargets = {} -- consumer-before-provider order for linking!

                local function add_list(dst, src)
                    for _, v in ipairs(src or {}) do dst[#dst + 1] = v end
                end

                -- Internal workspace deps (reverse pass for link order so consumers precede providers!)
                for _, depRec in ipairs(te.internal) do
                    local dt = depRec.target
                    local ds = pubSurface[dt.id] or {}
                    add_list(effIncs, ds.includes)
                    add_list(effDefs, ds.defines)
                    add_list(effCFlags, ds.compile_flags)
                    add_list(effLFlags, ds.link_flags)
                    add_list(effLibDirs, ds.libdirs)
                    if depRec.visibility == "public" then
                        add_list(expIncs, ds.includes)
                        add_list(expDefs, ds.defines)
                        add_list(expCFlags, ds.compile_flags)
                        add_list(expLFlags, ds.link_flags)
                        add_list(expLibDirs, ds.libdirs)
                        add_list(expLibs, ds.libs)
                    end
                    -- Link closure: direct internal dep first, then its transitive static/link deps
                    effDepTargets[#effDepTargets + 1] = dt.id
                    for _, transId in ipairs(linkClosure[dt.id] or {}) do
                        effDepTargets[#effDepTargets + 1] = transId
                    end
                    add_list(effLibs, ds.libs)
                end

                -- External Store deps
                for _, extRec in ipairs(te.external) do
                    local em = extRec.manifest
                    add_list(effIncs, em.includes)
                    add_list(effDefs, em.defines)
                    add_list(effLibDirs, em.libdirs)
                    add_list(effLibs, em.libs)
                    if extRec.visibility == "public" then
                        add_list(expIncs, em.includes)
                        add_list(expDefs, em.defines)
                        add_list(expLibDirs, em.libdirs)
                        add_list(expLibs, em.libs)
                    end
                end

                -- Deduplicate dep targets keeping LAST occurrence (or first for consumer-before-provider:
                -- keeping LAST ensures deeper providers appear AFTER all consumers!).
                local orderedDepTargets = {}
                local lastPos = {}
                for idx, id in ipairs(effDepTargets) do lastPos[id] = idx end
                for idx, id in ipairs(effDepTargets) do
                    if lastPos[id] == idx then orderedDepTargets[#orderedDepTargets + 1] = id end
                end

                pubSurface[t.id] = {
                    includes = util.uniq(expIncs),
                    defines = util.uniq(expDefs),
                    compile_flags = util.uniq(expCFlags),
                    link_flags = util.uniq(expLFlags),
                    libdirs = util.uniq(expLibDirs),
                    libs = util.uniq(expLibs),
                }
                linkClosure[t.id] = orderedDepTargets

                local rt = {
                    id = t.id,
                    name = t.name,
                    output_name = t.output_name,
                    workspace = t.workspace,
                    dir = t.dir,
                    kind = t.kind,
                    sources = util.deepcopy(t.sources),
                    inputs = util.deepcopy(t.inputs),
                    output = t.output,
                    command = t.command,
                    std = t.std,
                    pic = t.pic,
                    cxx = t.cxx,
                    install = t.install,
                    includes = util.uniq(effIncs),
                    defines = util.uniq(effDefs),
                    compile_flags = util.uniq(effCFlags),
                    link_flags = util.uniq(effLFlags),
                    libdirs = util.uniq(effLibDirs),
                    libs = util.uniq(effLibs),
                    rpaths = util.uniq(t.rpaths or {}),
                    dep_targets = orderedDepTargets,
                    install_headers = util.deepcopy(t.install_headers),
                }
                resolvedTargets[#resolvedTargets + 1] = rt
                resolvedById[rt.id] = rt
            end

            local extCompdbFiles = {}
            for _, m in ipairs(externalManifests or {}) do
                if m.compdb and fs.isfile(m.compdb) then
                    extCompdbFiles[#extCompdbFiles + 1] = m.compdb
                end
            end

            return {
                root_dir = wsTree.root_dir,
                workspace = wsTree.root.name,
                version = wsTree.root.version,
                build_dir = buildDir,
                install_prefix = installPrefix,
                generator = opts.generator or wsTree.root.inherited.generator or DEFAULT_GEN,
                target_facts = opts.target_facts or {},
                workspaces = util.map(wsTree.order, function(n)
                    return { id = n.id, name = n.name, version = n.version, dir = n.dir, depth = n.depth, children = n.children }
                end),
                targets = resolvedTargets,
                by_id = resolvedById,
                external_compdb_files = util.uniq(extCompdbFiles),
            }
        end

        local function generate_from_dag(dagPlan, activeScope, opts)
            opts = opts or {}
            local genName = tostring(opts.generator or dagPlan.generator or DEFAULT_GEN):lower()
            local genCap = GEN_CAP_PREFIX .. genName
            local genApi = nil
            local sc = activeScope or scope
            if sc and type(sc.has) == "function" and sc:has(genCap) then
                genApi = sc:use(genCap)
            elseif sc and type(sc.service) == "function" then
                genApi = sc:service("build_generators", genName)
            end
            if not genApi or type(genApi.generate_ninja) ~= "function" then
                error("E_GENERATOR_NOT_INSTALLED: build generator '" .. genName
                      .. "' (" .. genCap .. ") is not installed in active store")
            end
            return genApi.generate_ninja(dagPlan, opts)
        end

        -- Three-tier port discovery (Boundary #78): `<project>/gcpkg-ports/` > `<store>/ports/` > `--ports`
        -- Strictly Store-isolated: NEVER probes `$HOME` (`/root/.gcpkg`) outside `--store`!
        local function project_roots(projectDir, baseRoots, y, storeRoot)
            local out = {}
            if projectDir then
                local listed = (y and y.ports) or { LOCAL_PORTS_DIR }
                if type(listed) == "string" then listed = { listed } end
                for _, p in ipairs(listed or {}) do
                    local d = util.isabs(tostring(p)) and tostring(p) or util.join(projectDir, tostring(p))
                    if is_within(d, projectDir) and fs.isdir(d) then out[#out + 1] = d end
                end
                local auto = util.join(projectDir, LOCAL_PORTS_DIR)
                if fs.isdir(auto) and not util.contains(out, auto) then out[#out + 1] = auto end
            end
            for _, r in ipairs(baseRoots or {}) do out[#out + 1] = r end
            return util.uniq(out)
        end

        local function effective_dependencies(projectDir, y, storeRoot)
            local out, seen = {}, {}
            local function push(spec)
                local nm = dep_name(spec)
                if nm ~= "" and not seen[nm] then
                    seen[nm] = true
                    out[#out + 1] = type(spec) == "table" and tostring(spec.id or spec.port or spec.name or spec[1]) or tostring(spec)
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
                elseif exp.slot_key and n.slot_key and exp.slot_key ~= n.slot_key then
                    diffs[#diffs + 1] = string.format("  ~ %s slot_key drift: locked=%s != planned=%s",
                        n.port_id, tostring(exp.slot_key), tostring(n.slot_key))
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
                project = (y and (y.workspace or y.project)) or util.basename(projectDir),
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
            local buildDir = opts.build_dir or util.join(gdir, "build")
            local installPrefix = opts.install_prefix or (y and y.install_prefix) or util.join(gdir, "install")
            fs.mkdirs(injectDir)
            fs.mkdirs(buildDir)
            fs.mkdirs(installPrefix)

            local linkOrdered = {}
            for _, m in ipairs(ordered or {}) do
                if m.exports_link_artifacts ~= false and not m.plugin_entry then
                    linkOrdered[#linkOrdered + 1] = m
                end
            end
            local sfs = (activeScope and type(activeScope.fs) == "function" and activeScope:fs()) or fs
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
                        if sfs.isdir(pcd) then pcDirs[#pcDirs + 1] = pcd end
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

        local function load_project_overrides(projDir, baseOptions, cliOverrides)
            local out = {}
            local function merge_map(src)
                if type(src) ~= "table" then return end
                for k, v in pairs(src) do
                    if type(v) == "table" then
                        out[k] = optionsMod.merge_port(out[k], v)
                    end
                end
            end
            merge_map(baseOptions)
            local optPath = util.join(projDir, ".gcpkg", "options.override.json")
            if fs.isfile(optPath) then
                local okO, ovDoc = pcall(json.decode, fs.read(optPath) or "{}")
                if okO then merge_map(ovDoc) end
            end
            merge_map(cliOverrides)
            return out
        end

        -----------------------------------------------------------------------
        -- 3. Phase 1: `gcpkg configure` / `gcpkg workspace configure` (ZERO compilation!)
        -----------------------------------------------------------------------
        local function parse_phase_args(args)
            local parsed = {
                dir = nil,
                build_dir = nil,
                install_prefix = nil,
                generator = nil,
                system = nil,
                frozen = false,
                reconfigure = false,
                to_store = false,
                install_store = nil,
                targets = {},
            }
            local i = 1
            while i <= #(args or {}) do
                local a = args[i]
                if a == "--frozen" or a == "--frozen-lockfile" then
                    parsed.frozen = true
                elseif a == "--reconfigure" then
                    parsed.reconfigure = true
                elseif a == "--to-store" then
                    parsed.to_store = true
                elseif a == "--build-dir" or a == "-B" then
                    i = i + 1; parsed.build_dir = args[i]
                elseif a:match("^%-%-build%-dir=(.+)$") then
                    parsed.build_dir = a:match("^%-%-build%-dir=(.+)$")
                elseif a == "--prefix" or a == "--install-prefix" then
                    i = i + 1; parsed.install_prefix = args[i]
                elseif a:match("^%-%-prefix=(.+)$") then
                    parsed.install_prefix = a:match("^%-%-prefix=(.+)$")
                elseif a:match("^%-%-install%-prefix=(.+)$") then
                    parsed.install_prefix = a:match("^%-%-install%-prefix=(.+)$")
                elseif a == "--install-store" then
                    i = i + 1; parsed.install_store = args[i]; parsed.to_store = true
                elseif a:match("^%-%-install%-store=(.+)$") then
                    parsed.install_store = a:match("^%-%-install%-store=(.+)$"); parsed.to_store = true
                elseif a == "--generator" or a == "-G" then
                    i = i + 1; parsed.generator = args[i]
                elseif a:match("^%-%-generator=(.+)$") then
                    parsed.generator = a:match("^%-%-generator=(.+)$")
                elseif a == "--build-target" or a == "-t" then
                    i = i + 1; if args[i] then parsed.targets[#parsed.targets + 1] = args[i] end
                elseif a:match("^%-%-build%-target=(.+)$") then
                    parsed.targets[#parsed.targets + 1] = a:match("^%-%-build%-target=(.+)$")
                elseif a:match("^%-%-system=(.+)$") then
                    parsed.system = a:match("^%-%-system=(.+)$")
                elseif a:match("^%-%-systems=(.+)$") then
                    parsed.system = a:match("^%-%-systems=(.+)$")
                elseif not a:match("^%-") then
                    if not parsed.dir and (a == "." or a == ".." or a:find("/", 1, true) or a:find("\\", 1, true)) then
                        parsed.dir = a
                    else
                        parsed.targets[#parsed.targets + 1] = a
                    end
                end
                i = i + 1
            end
            return parsed
        end

        local function authorize_and_find_root(rawDir, cliCtx)
            local cwdAbs = norm_path(fs.cwd())
            local startAbs = norm_path(rawDir and (util.isabs(rawDir) and rawDir or util.join(cwdAbs, rawDir)) or cwdAbs)
            cliCtx.allow_write_root(startAbs)
            if find_manifest_in_dir(startAbs) then return startAbs end
            local dir = startAbs
            for _ = 1, 16 do
                local parent = util.dirname(dir)
                if parent == dir or not is_within(parent, cwdAbs) then break end
                cliCtx.allow_write_root(parent)
                if find_manifest_in_dir(parent) then return parent end
                dir = parent
            end
            return nil
        end

        local function run_configure(pargs, cliCtx)
            local projectDir = authorize_and_find_root(pargs.dir, cliCtx)
            if not projectDir then
                error("E_WORKSPACE_INVALID_MEMBER: not inside a gcpkg workspace/project (no workspace.yaml or gcpkg.yaml found)")
            end
            local wsTree = load_workspace_tree(projectDir)
            local rootDoc = wsTree.root.doc or {}

            local buildDir = pargs.build_dir
                and (util.isabs(pargs.build_dir) and norm_path(pargs.build_dir) or norm_path(util.join(projectDir, pargs.build_dir)))
                or util.join(projectDir, DEFAULT_BUILD_SUB)
            local installPrefix = pargs.install_prefix
                and (util.isabs(pargs.install_prefix) and norm_path(pargs.install_prefix) or norm_path(util.join(projectDir, pargs.install_prefix)))
                or (rootDoc.install_prefix and norm_path(rootDoc.install_prefix))
                or util.join(projectDir, DEFAULT_INSTALL_SUB)
            cliCtx.allow_write_root(buildDir)
            cliCtx.allow_write_root(installPrefix)

            local genName = tostring(pargs.generator or wsTree.root.inherited.generator or DEFAULT_GEN):lower()
            local roots = project_roots(projectDir, cliCtx.ports, rootDoc, cliCtx.store and cliCtx.store.root)
            local providers = util.merge(wsTree.root.inherited.providers or {}, (cliCtx.opts and cliCtx.opts.providers) or {})
            local overrides = load_project_overrides(projectDir, wsTree.root.inherited.options, cliCtx.opts and cliCtx.opts.overrides)

            local extReqs = collect_external_requests(wsTree)
            local planReqs = util.deepcopy(extReqs)
            -- Ensure generator port is planned/installed if known, else let activeScope check fail closed with E_GENERATOR_NOT_INSTALLED!
            local genCap = GEN_CAP_PREFIX .. genName
            local preScope = cliCtx.load_store_scope()
            if not preScope:has(genCap) and GEN_PORTS[genName] then
                planReqs[#planReqs + 1] = GEN_PORTS[genName]
            end

            local plan = cliCtx.plan(planReqs, { ports = roots, cli_providers = providers, overrides = overrides })
            if pargs.frozen or (cliCtx.opts and cliCtx.opts.frozen) or rootDoc.frozen_lockfile == true then
                verify_lock_pre_dag(projectDir, plan.order, cliCtx.target_profile_id, providers)
            end

            local installed = cliCtx.install(planReqs, { ports = roots, cli_providers = providers, overrides = overrides })
            local depReadRoots = {}
            for _, m in ipairs(installed or {}) do
                if type(m.prefix) == "string" and m.prefix ~= "" then depReadRoots[#depReadRoots + 1] = m.prefix end
            end
            local activeScope = cliCtx.load_store_scope({ read_roots = depReadRoots })

            -- Check ABI compatibility across all installed external Store dependencies
            local allDepsForAbi = util.deepcopy(installed or {})
            if #allDepsForAbi > 0 then
                local chk = tc.check_graph(allDepsForAbi)
                if not chk.compatible then
                    error("workspace ABI/compatibility check failed:\n  " .. table.concat(chk.errors, "\n  "))
                end
            end

            local dagPlan = solve_unified_dag(wsTree, installed, {
                build_dir = buildDir,
                install_prefix = installPrefix,
                generator = genName,
                target_facts = cliCtx.target_facts,
            })

            local genRes = generate_from_dag(dagPlan, activeScope, {
                generator = genName,
                toolchain = tc,
                compdb = tc.compdb,
                write_root_compdb = true,
                write_clangd = true,
            })

            local graphSnapshotPath = util.join(buildDir, "gcpkg-graph.json")
            fs.write(graphSnapshotPath, json.encode({
                workspace = dagPlan.workspace,
                version = dagPlan.version,
                root_dir = dagPlan.root_dir,
                build_dir = dagPlan.build_dir,
                install_prefix = dagPlan.install_prefix,
                generator = dagPlan.generator,
                workspaces = dagPlan.workspaces,
                targets = dagPlan.targets,
                target_outputs = genRes.target_outputs,
            }, true) .. "\n")

            local injection = generate_inject(projectDir, rootDoc, installed, activeScope, {
                build_dir = buildDir,
                install_prefix = installPrefix,
                host_facts = cliCtx.host_facts,
                target_facts = cliCtx.target_facts,
            })
            write_lock(projectDir, rootDoc, cliCtx.target_profile_id, providers, installed)

            log.step(string.format(
                "configured %s (%d workspace(s), %d target(s), %d compdb entries -> %s, %s)",
                dagPlan.workspace, #dagPlan.workspaces, #dagPlan.targets,
                tonumber(genRes.compdb_count or 0), genRes.build_ninja,
                tostring(genRes.root_compdb or genRes.compdb)
            ))

            return {
                project_dir = projectDir,
                build_dir = buildDir,
                install_prefix = installPrefix,
                ws_tree = wsTree,
                dag = dagPlan,
                gen = genRes,
                installed = installed,
                injection = injection,
                active_scope = activeScope,
            }
        end

        local function cmd_configure(args, cliCtx)
            local pargs = parse_phase_args(args)
            run_configure(pargs, cliCtx)
            return 0
        end

        -----------------------------------------------------------------------
        -- 4. Phase 2: `gcpkg build` (Two-Phase Ninja OR Legacy Chained Inner Systems)
        -----------------------------------------------------------------------
        local function execute_ninja_build(cfgInfo, targets, cliCtx)
            local activeScope = cfgInfo.active_scope or cliCtx.load_store_scope()
            local ninjaApi = activeScope:has("@build-system:ninja") and activeScope:use("@build-system:ninja")
                or activeScope:service("build_systems", "ninja")
            if not ninjaApi then
                error("E_GENERATOR_NOT_INSTALLED: plugins/systems/ninja (@build-system:ninja) is not installed in store")
            end
            local jobs = (cliCtx.opts and cliCtx.opts.jobs) or 4
            ninjaApi.all({
                cwd = cfgInfo.build_dir,
                jobs = jobs,
                targets = targets,
                export_compdb = false, -- Already generated upfront during Phase 1 `configure`!
                exec = function(cmd, eopts)
                    return activeScope:exec(cmd, util.merge({ cwd = cfgInfo.build_dir, clean_env = true }, eopts or {}))
                end,
                capture = function(cmd, eopts)
                    return activeScope:capture(cmd, util.merge({ cwd = cfgInfo.build_dir, clean_env = true }, eopts or {}))
                end,
                ctx_dep = function(id) return activeScope:dep(id) end,
            })
        end

        local function cmd_build(args, cliCtx)
            local pargs = parse_phase_args(args)
            local projectDir = authorize_and_find_root(pargs.dir, cliCtx)
            if not projectDir then
                error("not inside a gcpkg project/workspace (no workspace.yaml or gcpkg.yaml found); run `gcpkg init` first")
            end
            local wsTree = load_workspace_tree(projectDir)
            local rootDoc = wsTree.root.doc or {}

            -- Two-phase native DAG build when workspace declares `targets:` or nested `workspaces:`/`members:`
            if wsTree.has_native_graph and not pargs.system then
                local buildDir = pargs.build_dir
                    and (util.isabs(pargs.build_dir) and norm_path(pargs.build_dir) or norm_path(util.join(projectDir, pargs.build_dir)))
                    or util.join(projectDir, DEFAULT_BUILD_SUB)
                local ninjaFile = util.join(buildDir, "build.ninja")
                local cfgInfo
                if pargs.reconfigure or not fs.isfile(ninjaFile) then
                    cfgInfo = run_configure(pargs, cliCtx)
                else
                    cliCtx.allow_write_root(buildDir)
                    cfgInfo = {
                        project_dir = projectDir,
                        build_dir = buildDir,
                        ws_tree = wsTree,
                        active_scope = cliCtx.load_store_scope(),
                    }
                end
                local buildTargets = util.deepcopy(pargs.targets or {})
                -- If user passed `--target <targetName>` and it matches a workspace target (not a cross-profile!), honor it
                if #buildTargets == 0 and cliCtx.opts and cliCtx.opts.target then
                    local tCand = tostring(cliCtx.opts.target)
                    if wsTree.targets_by_id[tCand] or wsTree.targets_by_short[tCand] then
                        buildTargets = { tCand }
                    end
                end
                execute_ninja_build(cfgInfo, buildTargets, cliCtx)
                log.step("built workspace " .. tostring(wsTree.root.name) .. " via " .. ninjaFile)
                return 0
            end

            -- Legacy chained inner build-systems path (`systems: [conan, cmake]`, etc.)
            local y = rootDoc
            local roots = project_roots(projectDir, cliCtx.ports, y, cliCtx.store and cliCtx.store.root)
            local deps = effective_dependencies(projectDir, y, cliCtx.store.root)
            local reqSystems = parse_systems_list(pargs.system or y.systems or y.system)
            local reqSpecs = {}
            for _, d in ipairs(deps) do reqSpecs[#reqSpecs + 1] = d end
            for _, sysName in ipairs(reqSystems) do
                if sysName == "conan" or sysName == "vcpkg" then
                    reqSpecs[#reqSpecs + 1] = "plugins/channels/" .. sysName
                elseif sysName ~= "auto" and sysName ~= "none" then
                    reqSpecs[#reqSpecs + 1] = "plugins/systems/" .. sysName
                end
            end

            local providers = util.merge(y.providers or {}, (cliCtx.opts and cliCtx.opts.providers) or {})
            local overrides = load_project_overrides(projectDir, y.options, cliCtx.opts and cliCtx.opts.overrides)
            local plan = cliCtx.plan(reqSpecs, { ports = roots, cli_providers = providers, overrides = overrides })

            if pargs.frozen or (cliCtx.opts and cliCtx.opts.frozen) or y.frozen_lockfile == true then
                verify_lock_pre_dag(projectDir, plan.order, cliCtx.target_profile_id, providers)
            end

            local installed = cliCtx.install(reqSpecs, { ports = roots, cli_providers = providers, overrides = overrides })
            local depReadRoots = {}
            for _, m in ipairs(installed or {}) do
                if type(m.prefix) == "string" and m.prefix ~= "" then depReadRoots[#depReadRoots + 1] = m.prefix end
            end
            local activeScope = cliCtx.load_store_scope({ read_roots = depReadRoots })

            if #installed > 0 then
                local chk = tc.check_graph(installed)
                if not chk.compatible then
                    error("project ABI/compatibility check failed:\n  " .. table.concat(chk.errors, "\n  "))
                end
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
                    log.warn("no installed build-system plugin matched markers in " .. projectDir)
                end
            end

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

        -----------------------------------------------------------------------
        -- 5. Preserve Full `install` Capability (`--prefix` AND Isomorphic `--store` Commit!)
        -----------------------------------------------------------------------
        local function cmd_workspace_install(args, cliCtx)
            local pargs = parse_phase_args(args)
            local cfgInfo = run_configure(pargs, cliCtx)
            execute_ninja_build(cfgInfo, { "all" }, cliCtx)

            local installDst = cfgInfo.install_prefix
            if pargs.to_store then
                local targetStoreRoot = pargs.install_store or (cliCtx.store and cliCtx.store.root)
                assert(targetStoreRoot and targetStoreRoot ~= "", "workspace install --to-store requires a valid --store")
                cliCtx.allow_write_root(targetStoreRoot)
                local stageDir = util.join(cfgInfo.build_dir, ".store-stage")
                if fs.isdir(stageDir) then fs.rm(stageDir) end
                fs.mkdirs(stageDir)
                installDst = stageDir
            end

            -- Copy built outputs & exported headers cleanly into installDst (using pure fs APIs so no shell `cp` allowlist issues!)
            local exportedLibs, hasInclude, hasLib, hasBin = {}, false, false, false
            for _, t in ipairs(cfgInfo.dag.targets or {}) do
                local outPath = cfgInfo.gen.target_outputs and cfgInfo.gen.target_outputs[t.id]
                if t.install ~= false and outPath and fs.isfile(outPath) then
                    local sub = (t.kind == "executable") and "bin" or "lib"
                    local dstDir = util.join(installDst, sub)
                    fs.mkdirs(dstDir)
                    local dstFile = util.join(dstDir, util.basename(outPath))
                    fs.copy(outPath, dstFile)
                    if sub == "bin" then
                        hasBin = true
                        pcall(fs.chmod, dstFile, 493)
                    else
                        hasLib = true
                        exportedLibs[#exportedLibs + 1] = tostring(t.output_name or t.name)
                    end
                end
                for _, hdr in ipairs(t.install_headers or {}) do
                    if fs.isfile(hdr.src) then
                        local dstH = util.join(installDst, "include", hdr.rel)
                        fs.mkdirs(util.dirname(dstH))
                        fs.copy(hdr.src, dstH)
                        hasInclude = true
                    end
                end
            end

            if pargs.to_store then
                local gcpkgShare = util.join(installDst, "share", "gcpkg")
                fs.mkdirs(gcpkgShare)
                local rootUse = util.join(cfgInfo.project_dir, "use.lua")
                if fs.isfile(rootUse) then
                    fs.copy(rootUse, util.join(gcpkgShare, "use.lua"))
                else
                    fs.write(util.join(gcpkgShare, "use.lua"), TMPL.port_use_lua or "")
                end
                local rtDepKeys = {}
                for _, m in ipairs(cfgInfo.installed or {}) do
                    if m.exports_link_artifacts ~= false and not m.plugin_entry and m.key then
                        rtDepKeys[#rtDepKeys + 1] = m.key
                    end
                end
                local committed = cliCtx.commit_artifact(installDst, {
                    name = "workspaces/" .. tostring(cfgInfo.dag.workspace),
                    version = tostring(cfgInfo.dag.version or "0.1.0"),
                    use_entry = "share/gcpkg/use.lua",
                    includes = hasInclude and { "include" } or {},
                    libdirs = hasLib and { "lib" } or {},
                    libs = util.uniq(exportedLibs),
                    binaries = hasBin and { "bin" } or {},
                    runtime_deps = util.uniq(rtDepKeys),
                }, {
                    store_root = pargs.install_store or (cliCtx.store and cliCtx.store.root),
                    force = cliCtx.opts and cliCtx.opts.force,
                    prefix_rel_fields = { "includes", "libdirs", "binaries" },
                })
                log.step("installed workspace " .. tostring(committed.name) .. " @" .. tostring(committed.version)
                    .. " -> store slot " .. tostring(committed.key))
                return 0
            end

            log.step("installed workspace " .. tostring(cfgInfo.dag.workspace) .. " -> " .. installDst)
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
            local projectDir = authorize_and_find_root(nil, cliCtx)
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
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
            local projectDir = authorize_and_find_root(nil, cliCtx)
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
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
            local projectDir = authorize_and_find_root(nil, cliCtx)
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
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
            local projectDir = authorize_and_find_root(args[1], cliCtx)
            if not projectDir then error("not inside a gcpkg project (no gcpkg.yaml found)") end
            local y = read_yaml_safe(select(1, find_manifest_in_dir(projectDir)))
            local roots = project_roots(projectDir, cliCtx.ports, y, cliCtx.store and cliCtx.store.root)
            local deps = effective_dependencies(projectDir, y, cliCtx.store.root)
            local providers = util.merge(y.providers or {}, (cliCtx.opts and cliCtx.opts.providers) or {})
            local overrides = load_project_overrides(projectDir, y.options, cliCtx.opts and cliCtx.opts.overrides)
            local installed = cliCtx.install(deps, { ports = roots, cli_providers = providers, overrides = overrides })
            local depReadRoots = {}
            for _, m in ipairs(installed or {}) do
                if type(m.prefix) == "string" and m.prefix ~= "" then depReadRoots[#depReadRoots + 1] = m.prefix end
            end
            local activeScope = cliCtx.load_store_scope({ read_roots = depReadRoots })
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

        local function slice_rest(args, startIdx)
            local out = {}
            for i = startIdx, #(args or {}) do out[#out + 1] = args[i] end
            return out
        end

        local function cmd_workspace(args, cliCtx)
            local sub = args[1]
            if sub == "new" then
                local d = assert(args[2], "usage: gcpkg workspace new <DIR>")
                cliCtx.allow_write_root(d)
                fs.mkdirs(d)
                fs.write(util.join(d, "workspace.yaml"), string.format(TMPL.workspace_new_yaml or "schema: 2\nworkspace: %s\n", util.basename(d)))
                log.step("initialized isomorphic nested workspace at " .. d)
                return 0
            elseif sub == "configure" then
                return cmd_configure(slice_rest(args, 2), cliCtx)
            elseif sub == "build" then
                return cmd_build(slice_rest(args, 2), cliCtx)
            elseif sub == "install" then
                return cmd_workspace_install(slice_rest(args, 2), cliCtx)
            end

            local wsRoot = authorize_and_find_root(args[2], cliCtx)
            if not wsRoot then error("not inside a workspace (no workspace.yaml or gcpkg.yaml found)") end
            local wsTree = load_workspace_tree(wsRoot)

            if sub == "status" or sub == "list" or sub == "tree" or not sub then
                log.step(string.format("workspace %s (%d nested workspace(s), %d target(s))",
                    wsTree.root.name, #wsTree.order, #wsTree.targets))
                local function print_ws(wsId, indent)
                    local n = wsTree.nodes_by_id[wsId]
                    if not n then return end
                    log.info(string.format("%s- %s (%s) [%d target(s)]", indent, n.name, n.id, #n.targets))
                    for _, t in ipairs(n.targets) do
                        log.info(string.format("%s    * target %s (%s, %d src)", indent, t.id, t.kind, #t.sources))
                    end
                    for _, cid in ipairs(n.children) do
                        print_ws(cid, indent .. "  ")
                    end
                end
                print_ws(wsTree.root.id, "")
                return 0
            elseif sub == "sync" or sub == "update" then
                cliCtx.allow_write_root(wsRoot)
                local activeScope = cliCtx.load_store_scope()
                local gitApi = activeScope:has("@vcs:git") and activeScope:use("@vcs:git") or nil
                local synced, total = 0, 0
                for _, wsNode in ipairs(wsTree.order) do
                    for _, r in ipairs(wsNode.repos or {}) do
                        total = total + 1
                        local rp = util.join(wsNode.dir, r.path or r.name or "")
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
                end
                log.step("workspace " .. sub .. ": " .. tostring(synced) .. "/" .. tostring(total) .. " repo(s) synced")
                return 0
            end
            error("unknown workspace subcommand: " .. tostring(sub))
        end

        local api = {
            find_project_root = find_project_root,
            find_workspace_root = find_workspace_root,
            load_workspace_tree = load_workspace_tree,
            collect_external_requests = collect_external_requests,
            solve_unified_dag = solve_unified_dag,
            generate_from_dag = generate_from_dag,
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
                configure = { handler = cmd_configure, summary = "Phase 1: solve nested workspace DAG and generate build.ninja + compile_commands.json (0 compilation)" },
                build = { handler = cmd_build, summary = "Phase 2: build nested workspace via generated build.ninja (or inner systems)" },
                new = { handler = cmd_new, summary = "Scaffold a new gcpkg project directory" },
                init = { handler = cmd_init, summary = "Initialize gcpkg project in current directory" },
                add = { handler = cmd_add, summary = "Add dependencies to project gcpkg.yaml" },
                remove = { handler = cmd_remove, summary = "Remove dependencies from project gcpkg.yaml" },
                set = { handler = cmd_set, summary = "Persist per-port project options" },
                inject = { handler = cmd_inject, summary = "Generate .gcpkg/inject/ files for installed build systems" },
                port = { handler = cmd_port, summary = "Scaffold a new schema:2 port (features.yaml + build.lua + use.lua)" },
                workspace = { handler = cmd_workspace, summary = "Manage nested isomorphic workspaces (new/configure/build/install/status/tree/sync)" },
                sync = { handler = function(_, c) return cmd_workspace({ "sync" }, c) end, summary = "Sync managed workspace repos" },
                update = { handler = function(_, c) return cmd_workspace({ "update" }, c) end, summary = "Update managed workspace repos" },
                status = { handler = function(_, c) return cmd_workspace({ "status" }, c) end, summary = "Show workspace status" },
                tree = { handler = function(_, c) return cmd_workspace({ "tree" }, c) end, summary = "Show workspace dependency tree" },
            },
        }
    end,
}
