-- gcpkg.inspect -- Pure microkernel Store & Artifact introspection, complete dependency
-- graph, recursive structural tree (including per-artifact file trees), reverse-dependency
-- impact (`why`), artifact diff (`diff`), file ownership (`owns`), resolution explanation
-- (`explain`), and Store health / pin / cross-store diff diagnostics (Boundary #86).
--
-- Microkernel invariant: 100% domain-agnostic (ZERO compiler/OS/VCS/archive knowledge).
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local store = require("gcpkg.store")
local config = require("gcpkg.config")
local version = require("gcpkg.version")
local sandbox = require("gcpkg.sandbox")
local safety = require("gcpkg.safety")
local M = {}

local function fmt_bytes(n)
    n = tonumber(n) or 0
    if n < 1024 then return tostring(n) .. " B" end
    if n < 1024 * 1024 then return string.format("%.1f KiB", n / 1024) end
    if n < 1024 * 1024 * 1024 then return string.format("%.1f MiB", n / (1024 * 1024)) end
    return string.format("%.2f GiB", n / (1024 * 1024 * 1024))
end

local function is_inside_dir(path, root)
    if type(path) ~= "string" or type(root) ~= "string" or path == "" or root == "" then
        return false
    end
    local p = path:gsub("\\", "/"):gsub("/+$", "")
    local r = root:gsub("\\", "/"):gsub("/+$", "")
    return p == r or util.startswith(p, r .. "/")
end

local function is_safe_walk_prefix(st, m)
    if not m or type(m.prefix) ~= "string" or m.prefix == "" then return false end
    if m.scope == "system" then return false end
    if st and st.pkg and is_inside_dir(m.prefix, st.pkg) then return true end
    return false
end

-- Build reverse dependency maps for `runtime_deps`, `build_deps`, and `consume_deps`.
function M.build_reverse_maps(allManifests)
    local rtRev, bldRev, conRev = {}, {}, {}
    for k, m in pairs(allManifests or {}) do
        for _, rk in ipairs(m.runtime_deps or {}) do
            local b = rtRev[rk]; if not b then b = {}; rtRev[rk] = b end
            b[#b + 1] = k
        end
        for _, bk in ipairs(m.build_deps or {}) do
            local b = bldRev[bk]; if not b then b = {}; bldRev[bk] = b end
            b[#b + 1] = k
        end
        for _, ck in ipairs(m.consume_deps or {}) do
            local b = conRev[ck]; if not b then b = {}; conRev[ck] = b end
            b[#b + 1] = k
        end
    end
    for _, list in pairs(rtRev) do table.sort(list) end
    for _, list in pairs(bldRev) do table.sort(list) end
    for _, list in pairs(conRev) do table.sort(list) end
    return rtRev, bldRev, conRev
end

-- Assess health of a single manifest (§8.12 Model 4: `FOREIGN_HOST != BROKEN != ORPHAN`).
function M.check_artifact_health(st, m, allManifests)
    local issues = {}
    local findings = {}
    local runnable = true
    local consumable = true
    local broken = false
    local degraded = false
    local curHost = store.host_id()

    if m.install_state == "retired" then
        broken = true; runnable = false; consumable = false
        findings[#findings + 1] = { code = "RETIRED", message = "artifact is retired" }
        issues[#issues + 1] = "artifact is retired"
    end
    if not m.prefix or not fs.isdir(m.prefix) then
        broken = true; runnable = false; consumable = false
        local msg = "missing prefix: " .. tostring(m.prefix)
        findings[#findings + 1] = { code = "MISSING_PREFIX", message = msg }
        issues[#issues + 1] = msg
    end
    if m.scope == "system" then
        if m.host_id and m.host_id ~= "" and m.host_id ~= curHost then
            degraded = true; runnable = false
            local msg = "foreign host_id: " .. tostring(m.host_id) .. " (current: " .. curHost .. ")"
            findings[#findings + 1] = { code = "FOREIGN_HOST", message = msg }
            issues[#issues + 1] = msg
        else
            for _, lp in ipairs(m.liveness_paths or {}) do
                if not fs.exists(lp) then
                    broken = true; runnable = false; consumable = false
                    local msg = "missing liveness path: " .. tostring(lp)
                    findings[#findings + 1] = { code = "SYSTEM_DRIFT", message = msg }
                    issues[#issues + 1] = msg
                end
            end
        end
    end
    local function dep_key(entry)
        if type(entry) == "string" then return entry end
        if type(entry) == "table" then return entry.output_key or entry.key end
        return nil
    end
    for _, rawRk in ipairs(m.runtime_deps or {}) do
        local rk = dep_key(rawRk)
        if rk and allManifests and (not allManifests[rk] or allManifests[rk].install_state == "retired") then
            broken = true; runnable = false
            local msg = "missing runtime_dep: " .. tostring(rk)
            findings[#findings + 1] = { code = "MISSING_RUNTIME_DEP", message = msg }
            issues[#issues + 1] = msg
        end
    end
    for _, rawCk in ipairs(m.consume_deps or {}) do
        local ck = dep_key(rawCk)
        if ck and allManifests and (not allManifests[ck] or allManifests[ck].install_state == "retired") then
            degraded = true; consumable = false
            local msg = "missing consume_dep: " .. tostring(ck)
            findings[#findings + 1] = { code = "MISSING_CONSUME_DEP", message = msg }
            issues[#issues + 1] = msg
        end
    end
    -- §8.12 Model 4 / AC-048: uninstalled historical build_deps only add an informational
    -- `BUILD_INPUTS_MISSING` diagnostic and NEVER mark an installed artifact `broken`!
    for _, rawBk in ipairs(m.build_deps or {}) do
        local bk = dep_key(rawBk)
        if bk and allManifests and (not allManifests[bk] or allManifests[bk].install_state == "retired") then
            findings[#findings + 1] = {
                code = "BUILD_INPUTS_MISSING",
                message = "historical build_dep no longer installed: " .. tostring(bk),
            }
        end
    end
    local status = broken and "broken" or (degraded and "degraded" or "healthy")
    return {
        status = status,
        findings = findings,
        runnable = runnable,
        consumable = consumable,
        ok = (not broken),
        issues = issues,
    }
end

-- Safely scan a directory tree (never follows directory symlinks).
function M.scan_dir_tree(dirPath, maxDepth)
    local stats = { file_count = 0, dir_count = 0, symlink_count = 0, total_bytes = 0 }
    if not dirPath or not fs.isdir(dirPath) then
        return nil, stats
    end
    local function walk(curPath, name, depth)
        local node = { name = name, type = "dir", children = {} }
        if maxDepth and depth > maxDepth then
            node.truncated = true
            return node
        end
        local entries = fs.listdir(curPath) or {}
        table.sort(entries)
        for _, childName in ipairs(entries) do
            local childPath = util.join(curPath, childName)
            if fs.is_symlink(childPath) then
                stats.symlink_count = stats.symlink_count + 1
                local target = fs.readlink(childPath) or fs.realpath(childPath)
                node.children[#node.children + 1] = {
                    name = childName,
                    type = "symlink",
                    target = target,
                }
            elseif fs.isdir(childPath) then
                stats.dir_count = stats.dir_count + 1
                node.children[#node.children + 1] = walk(childPath, childName, depth + 1)
            else
                local sz = fs.size(childPath) or 0
                stats.file_count = stats.file_count + 1
                stats.total_bytes = stats.total_bytes + sz
                node.children[#node.children + 1] = {
                    name = childName,
                    type = "file",
                    size = sz,
                }
            end
        end
        return node
    end
    local tree = walk(dirPath, util.basename(dirPath), 1)
    return tree, stats
end

-- Scan safe artifact file structure:
--   - `scope == "store"` inside `<store>/pkg/`: full prefix tree
--   - `scope == "system"`: ONLY `<store>/pkg/<key>` slot metadata (if present) + bound host paths
--     (NEVER walks `/usr` or OS root!)
function M.scan_artifact_files(st, m, opts)
    opts = opts or {}
    local maxDepth = opts.file_depth
    if is_safe_walk_prefix(st, m) then
        local tree, stats = M.scan_dir_tree(m.prefix, maxDepth)
        return {
            kind = "store_prefix",
            root = m.prefix,
            stats = stats,
            tree = tree,
        }
    end
    local slotDir = (st and st.pkg and m.key) and util.join(st.pkg, m.key) or nil
    local slotTree, slotStats = nil, { file_count = 0, dir_count = 0, symlink_count = 0, total_bytes = 0 }
    if slotDir and fs.isdir(slotDir) then
        slotTree, slotStats = M.scan_dir_tree(slotDir, maxDepth)
    end
    return {
        kind = "system_projection",
        root = m.prefix,
        slot_dir = (slotTree and slotDir) or nil,
        stats = slotStats,
        tree = slotTree,
        bound_host = {
            external_origin = m.external_origin,
            bin_map = m.bin_map,
            binaries = m.binaries,
            liveness_paths = m.liveness_paths,
            host_provenance = m.host_provenance,
        },
    }
end

-- Load a store snapshot once for fast multi-query introspection.
function M.store_snapshot(st)
    local all = store.all_manifests(st)
    local activeSlots = store.read_active_slots(st)
    local storePins = config.read_pins(st)
    local explicitRoots = store.read_explicit_roots(st)
    local leased = store.active_leased_keys(st)
    local rtRev, bldRev, conRev = M.build_reverse_maps(all)
    return {
        store = st,
        store_id = st.store_id or store.read_store_id(st),
        all = all,
        active_slots = activeSlots,
        store_pins = storePins,
        explicit_roots = explicitRoots,
        leased = leased,
        runtime_rev = rtRev,
        build_rev = bldRev,
        consume_rev = conRev,
    }
end

-- Build a complete enriched artifact record with orthogonal `install_state` x `health` x `usage_marks`.
function M.enrich_artifact(snap, m, opts)
    opts = opts or {}
    local rec = util.deepcopy(m)
    rec.store = snap.store.root
    rec.store_id = snap.store_id
    rec.install_state = m.install_state or "committed"
    rec.active = (snap.active_slots[m.name] == m.key)
    rec.pinned = (snap.store_pins[m.name] == m.key or (m.rel_id and snap.store_pins[m.rel_id] == m.key)) == true
    rec.leased = (snap.leased[m.key] == true)
    rec.explicit_root = (snap.explicit_roots and snap.explicit_roots[m.key] ~= nil)
    rec.runtime_dependents = snap.runtime_rev[m.key] or {}
    rec.consume_dependents = snap.consume_rev and snap.consume_rev[m.key] or {}
    rec.build_dependents = snap.build_rev[m.key] or {}
    rec.dependents = rec.runtime_dependents
    rec.orphan = (#rec.runtime_dependents == 0 and #rec.consume_dependents == 0 and #rec.build_dependents == 0
                  and not rec.active and not rec.pinned and not rec.leased and not rec.explicit_root)
    local marks = {}
    if rec.active then marks[#marks + 1] = "ACTIVE" end
    if rec.pinned then marks[#marks + 1] = "PINNED" end
    if rec.leased then marks[#marks + 1] = "LEASED" end
    if rec.explicit_root then marks[#marks + 1] = "ROOT" end
    if rec.orphan then marks[#marks + 1] = "ORPHAN" end
    rec.usage_marks = marks
    rec.health = M.check_artifact_health(snap.store, m, snap.all)
    if opts.include_files then
        rec.files = M.scan_artifact_files(snap.store, m, opts)
    end
    return rec
end

-- Check whether an enriched artifact record matches optional CLI filter flags.
function M.matches_filters(rec, filters)
    if not filters then return true end
    if filters.mode and rec.mode ~= filters.mode then return false end
    if filters.profile and rec.profile_id ~= filters.profile then return false end
    if filters.scope and (rec.scope or "store") ~= filters.scope then return false end
    if filters.version then
        local okV = version.satisfies(rec.version or "0", filters.version)
                    or (rec.actual_version and version.satisfies(rec.actual_version, filters.version))
        if not okV then return false end
    end
    if type(filters.features) == "table" and #filters.features > 0 then
        local fset = {}
        for _, f in ipairs(rec.features or {}) do fset[f] = true end
        for _, reqF in ipairs(filters.features) do
            if reqF:sub(1, 1) == "-" then
                if fset[reqF:sub(2)] then return false end
            else
                local clean = reqF:sub(1, 1) == "+" and reqF:sub(2) or reqF
                if not fset[clean] then return false end
            end
        end
    end
    if filters.orphans and not rec.orphan then return false end
    if filters.broken and (rec.health and rec.health.ok) then return false end
    return true
end

-------------------------------------------------------------------------------
-- 1. Complete Dependency Graph + Complete Recursive Structural Tree
-------------------------------------------------------------------------------
function M.build_dependency_graph(snap, rootKey, opts)
    opts = opts or {}
    local includeRuntime = (opts.build_only ~= true)
    local includeConsume = (opts.build_only ~= true and opts.runtime_only ~= true)
    local includeBuild = (opts.runtime_only ~= true)
    local maxDepth = opts.depth
    local includeFiles = (opts.include_files == true)
    local expandShared = (opts.expand_shared == true)

    -- Optional historical provenance `--build-id` lookup (§8.11 Contract 5)
    local provenanceEvent = nil
    local rootM = snap.all[rootKey]
    if opts.build_id and rootM and rootM.derivation_key then
        for _, ev in ipairs(store.read_provenance(snap.store, rootM.derivation_key) or {}) do
            if ev.build_id == opts.build_id then
                provenanceEvent = ev
                break
            end
        end
    end

    local all = snap.all
    local nodes = {}        -- key -> enriched artifact record (or stub if missing)
    local edges = {}        -- { { from, to, kind, missing } }
    local seenEdge = {}
    local parentCount = {}  -- key -> count of distinct parents
    local parentSet = {}    -- key -> { [parentKey] = true }
    local runtimeSet = {}
    local consumeSet = {}
    local buildSet = {}
    local missingSet = {}
    local topoOrder = {}
    local topoVisited = {}

    local function ensure_node(k)
        if nodes[k] then return nodes[k] end
        local m = all[k]
        if not m then
            missingSet[k] = true
            nodes[k] = { key = k, missing = true, name = k }
            return nodes[k]
        end
        nodes[k] = M.enrich_artifact(snap, m, { include_files = includeFiles, file_depth = opts.file_depth })
        return nodes[k]
    end

    local function add_edge(fromK, toK, kind)
        local ek = fromK .. "|" .. kind .. "|" .. toK
        if not seenEdge[ek] then
            seenEdge[ek] = true
            edges[#edges + 1] = { from = fromK, to = toK, kind = kind, missing = (all[toK] == nil) }
        end
        local ps = parentSet[toK]; if not ps then ps = {}; parentSet[toK] = ps end
        if not ps[fromK] then
            ps[fromK] = true
            parentCount[toK] = (parentCount[toK] or 0) + 1
        end
    end

    -- Traverse 100% complete transitive graph (computing topo_order bottom-up).
    local function traverse(k, inStack)
        ensure_node(k)
        if topoVisited[k] then return end
        if inStack[k] then return end
        inStack[k] = true
        local m = all[k]
        if m then
            if includeRuntime then
                for _, rk in ipairs(m.runtime_deps or {}) do
                    runtimeSet[rk] = true
                    add_edge(k, rk, "runtime")
                    traverse(rk, inStack)
                end
            end
            if includeConsume then
                for _, ck in ipairs(m.consume_deps or {}) do
                    consumeSet[ck] = true
                    add_edge(k, ck, "consume")
                    traverse(ck, inStack)
                end
            end
            if includeBuild then
                local bList = (k == rootKey and provenanceEvent and provenanceEvent.execution_build_deps) or m.build_deps or {}
                for _, bk in ipairs(bList) do
                    buildSet[bk] = true
                    add_edge(k, bk, "build")
                    traverse(bk, inStack)
                end
            end
        end
        inStack[k] = nil
        topoVisited[k] = true
        topoOrder[#topoOrder + 1] = k
    end

    traverse(rootKey, {})

    local sharedNodes = {}
    for k, cnt in pairs(parentCount) do
        if cnt > 1 then sharedNodes[#sharedNodes + 1] = k end
    end
    table.sort(sharedNodes)
    local runtimeClosure = util.keys(runtimeSet)
    local consumeClosure = util.keys(consumeSet)
    local buildClosure = util.keys(buildSet)
    local missingNodes = util.keys(missingSet)

    local expandedOnce = {}
    local function build_tree(k, edgeKind, depth, anc)
        local rec = ensure_node(k)
        local item = {
            key = k,
            derivation_key = rec.derivation_key,
            output_name = rec.output_name or "default",
            edge_kind = edgeKind,
            port = rec.name,
            version = rec.version,
            actual_version = rec.actual_version,
            mode = rec.mode,
            scope = rec.scope,
            profile_id = rec.profile_id,
            features = rec.features,
            override_sig = rec.override_sig,
            external_origin = rec.external_origin,
            prefix = rec.prefix,
            binaries = rec.binaries,
            active = rec.active,
            pinned = rec.pinned,
            usage_marks = rec.usage_marks,
            health = rec.health,
            missing = rec.missing == true,
            shared_ref = false,
            cycle = false,
            children = {},
        }
        if includeFiles and rec.files then
            item.files = rec.files
        end
        if anc[k] then
            item.cycle = true
            return item
        end
        if rec.missing then
            return item
        end
        if expandedOnce[k] and not expandShared then
            item.shared_ref = true
            return item
        end
        expandedOnce[k] = true
        if maxDepth and depth >= maxDepth then
            local m = all[k]
            local childCount = (includeRuntime and #(m.runtime_deps or {}) or 0)
                               + (includeConsume and #(m.consume_deps or {}) or 0)
                               + (includeBuild and #(m.build_deps or {}) or 0)
            if childCount > 0 then item.truncated = true end
            return item
        end
        anc[k] = true
        local m = all[k]
        if includeRuntime then
            for _, rk in ipairs(m.runtime_deps or {}) do
                item.children[#item.children + 1] = build_tree(rk, "runtime", depth + 1, anc)
            end
        end
        if includeConsume then
            for _, ck in ipairs(m.consume_deps or {}) do
                item.children[#item.children + 1] = build_tree(ck, "consume", depth + 1, anc)
            end
        end
        if includeBuild then
            local bList = (k == rootKey and provenanceEvent and provenanceEvent.execution_build_deps) or m.build_deps or {}
            for _, bk in ipairs(bList) do
                item.children[#item.children + 1] = build_tree(bk, "build", depth + 1, anc)
            end
        end
        anc[k] = nil
        return item
    end

    local tree = build_tree(rootKey, "root", 1, {})

    return {
        store = snap.store.root,
        store_id = snap.store_id,
        root_key = rootKey,
        build_id = opts.build_id,
        provenance_event = provenanceEvent,
        artifact = nodes[rootKey],
        dependency_graph = {
            node_count = #util.keys(nodes),
            edge_count = #edges,
            runtime_closure_count = #runtimeClosure,
            consume_closure_count = #consumeClosure,
            build_closure_count = #buildClosure,
            shared_nodes = sharedNodes,
            missing_nodes = missingNodes,
            runtime_closure = runtimeClosure,
            consume_closure = consumeClosure,
            build_closure = buildClosure,
            topo_order = topoOrder,
            edges = edges,
            nodes = nodes,
        },
        tree = tree,
    }
end

-------------------------------------------------------------------------------
-- 2. Human-Readable Formatters (ASCII-safe for Linux UTF-8 & Windows GBK)
-------------------------------------------------------------------------------
function M.print_file_tree(fileInfo, indent)
    indent = indent or ""
    if not fileInfo then return end
    if fileInfo.kind == "system_projection" then
        print(indent .. "[system projection: prefix=" .. tostring(fileInfo.root or "") .. " (host root not walked)]")
        local bh = fileInfo.bound_host or {}
        if bh.external_origin and bh.external_origin ~= "" then
            print(indent .. "  external_origin: " .. tostring(bh.external_origin))
        end
        if type(bh.bin_map) == "table" and next(bh.bin_map) ~= nil then
            for _, bname in ipairs(util.keys(bh.bin_map)) do
                print(indent .. "  bin[" .. bname .. "] -> " .. tostring(bh.bin_map[bname]))
            end
        elseif type(bh.binaries) == "table" and #bh.binaries > 0 then
            print(indent .. "  binaries: " .. table.concat(bh.binaries, ", "))
        end
        if type(bh.liveness_paths) == "table" and #bh.liveness_paths > 0 then
            print(indent .. "  liveness: " .. table.concat(bh.liveness_paths, ", "))
        end
        if fileInfo.tree then
            local st = fileInfo.stats or {}
            print(indent .. "  slot metadata (" .. tostring(fileInfo.slot_dir) .. ") ["
                  .. tostring(st.file_count or 0) .. " file(s), " .. fmt_bytes(st.total_bytes) .. "]:")
            local function walk_print(node, pfx)
                local kids = node.children or {}
                for i, ch in ipairs(kids) do
                    local last = (i == #kids)
                    local conn = last and "`-- " or "|-- "
                    local nextPfx = pfx .. (last and "    " or "|   ")
                    if ch.type == "dir" then
                        print(pfx .. conn .. ch.name .. "/" .. (ch.truncated and " (...)" or ""))
                        walk_print(ch, nextPfx)
                    elseif ch.type == "symlink" then
                        print(pfx .. conn .. ch.name .. " -> " .. tostring(ch.target or "?"))
                    else
                        print(pfx .. conn .. ch.name .. " (" .. fmt_bytes(ch.size) .. ")")
                    end
                end
            end
            walk_print(fileInfo.tree, indent .. "    ")
        end
        return
    end
    local st = fileInfo.stats or {}
    print(indent .. "[files: " .. tostring(fileInfo.root or "") .. " ("
          .. tostring(st.dir_count or 0) .. " dir(s), "
          .. tostring(st.file_count or 0) .. " file(s), "
          .. tostring(st.symlink_count or 0) .. " symlink(s), "
          .. fmt_bytes(st.total_bytes) .. ")]")
    local function walk_print(node, pfx)
        if not node then return end
        local kids = node.children or {}
        for i, ch in ipairs(kids) do
            local last = (i == #kids)
            local conn = last and "`-- " or "|-- "
            local nextPfx = pfx .. (last and "    " or "|   ")
            if ch.type == "dir" then
                print(pfx .. conn .. ch.name .. "/" .. (ch.truncated and " (...)" or ""))
                walk_print(ch, nextPfx)
            elseif ch.type == "symlink" then
                print(pfx .. conn .. ch.name .. " -> " .. tostring(ch.target or "?"))
            else
                print(pfx .. conn .. ch.name .. " (" .. fmt_bytes(ch.size) .. ")")
            end
        end
    end
    walk_print(fileInfo.tree, indent)
end

local function format_tree_node_line(node)
    local edgeTag = (node.edge_kind == "root") and "" or ("[" .. tostring(node.edge_kind) .. "] ")
    if node.missing then
        return edgeTag .. tostring(node.key) .. " [MISSING IN STORE]"
    end
    local verStr = tostring(node.version or "?")
    if node.actual_version and tostring(node.actual_version) ~= verStr then
        verStr = verStr .. " (actual=" .. tostring(node.actual_version) .. ")"
    end
    local attrs = {
        "mode=" .. tostring(node.mode or "?"),
        "scope=" .. tostring(node.scope or "store"),
        "profile=" .. tostring(node.profile_id or "host"),
    }
    if type(node.features) == "table" and #node.features > 0 then
        attrs[#attrs + 1] = "feat=" .. table.concat(node.features, ",")
    end
    if node.override_sig and node.override_sig ~= "" then
        attrs[#attrs + 1] = "ov=" .. tostring(node.override_sig)
    end
    if node.external_origin and node.external_origin ~= "" then
        attrs[#attrs + 1] = "origin=" .. tostring(node.external_origin)
    end
    local badges = {}
    if node.active then badges[#badges + 1] = "ACTIVE" end
    if node.pinned then badges[#badges + 1] = "PINNED" end
    if node.health and not node.health.ok then badges[#badges + 1] = "BROKEN" end
    if node.shared_ref then badges[#badges + 1] = "SHARED (expanded above)" end
    if node.cycle then badges[#badges + 1] = "CYCLE" end
    local badgeStr = (#badges > 0) and (" [" .. table.concat(badges, ",") .. "]") or ""
    return string.format("%s%s @%s  key=%s  {%s}%s",
        edgeTag, tostring(node.port or node.key), verStr, tostring(node.key),
        table.concat(attrs, ", "), badgeStr)
end

function M.print_artifact_detail(rec, idx, total)
    local badges = util.deepcopy(rec.usage_marks or {})
    if rec.health and rec.health.status and rec.health.status ~= "healthy" then
        badges[#badges + 1] = rec.health.status:upper()
    end
    local badgeStr = (#badges > 0) and (" [" .. table.concat(badges, ",") .. "]") or ""
    local hdr = (idx and total) and string.format("[%d/%d] %s%s", idx, total, tostring(rec.key), badgeStr)
                or (tostring(rec.key) .. badgeStr)
    print(hdr)
    print("  port               : " .. tostring(rec.name or "?") .. "  version=" .. tostring(rec.version or "?")
          .. "  output=" .. tostring(rec.output_name or "default")
          .. ((rec.actual_version and tostring(rec.actual_version) ~= tostring(rec.version))
              and (" (actual=" .. tostring(rec.actual_version) .. ")") or ""))
    print("  mode / scope       : mode=" .. tostring(rec.mode or "?")
          .. "  scope=" .. tostring(rec.scope or "store")
          .. "  portable=" .. tostring(rec.portable ~= false)
          .. "  state=" .. tostring(rec.install_state or "committed"))
    print("  profile / host     : profile=" .. tostring(rec.profile_id or "host")
          .. (rec.host_id and ("  host_id=" .. tostring(rec.host_id)) or "")
          .. (rec.store_id and ("  store_id=" .. tostring(rec.store_id)) or ""))
    print("  features           : " .. ((type(rec.features) == "table" and #rec.features > 0) and table.concat(rec.features, ", ") or "(none)"))
    if type(rec.args) == "table" and #rec.args > 0 then
        print("  args               : " .. table.concat(rec.args, " "))
    end
    if type(rec.defines) == "table" and #rec.defines > 0 then
        print("  defines            : " .. table.concat(rec.defines, ", "))
    end
    if rec.external_origin and rec.external_origin ~= "" then
        print("  external_origin    : " .. tostring(rec.external_origin))
    end
    if type(rec.ext_opts) == "table" and next(rec.ext_opts) ~= nil then
        print("  ext_opts           : " .. json.encode(rec.ext_opts))
    end
    if type(rec.override) == "table" and next(rec.override) ~= nil then
        print("  override           : " .. json.encode(rec.override))
    end
    print("  prefix             : " .. tostring(rec.prefix or "")
          .. (rec.prefix_rel and ("  (rel=" .. tostring(rec.prefix_rel) .. ")") or ""))
    if type(rec.bin_map) == "table" and next(rec.bin_map) ~= nil then
        print("  bin_map            : " .. json.encode(rec.bin_map))
    elseif type(rec.binaries) == "table" and #rec.binaries > 0 then
        print("  binaries           : " .. table.concat(rec.binaries, ", "))
    end
    if type(rec.liveness_paths) == "table" and #rec.liveness_paths > 0 then
        print("  liveness_paths     : " .. table.concat(rec.liveness_paths, ", "))
    end
    if type(rec.runtime_contracts) == "table" and #rec.runtime_contracts > 0 then
        print("  runtime_contracts  : " .. json.encode(rec.runtime_contracts))
    end
    if type(rec.host_provenance) == "table" then
        print("  host_provenance    : " .. json.encode(rec.host_provenance))
    end
    print("  runtime_deps       : " .. ((type(rec.runtime_deps) == "table" and #rec.runtime_deps > 0) and table.concat(rec.runtime_deps, ", ") or "(none)"))
    print("  consume_deps       : " .. ((type(rec.consume_deps) == "table" and #rec.consume_deps > 0) and table.concat(rec.consume_deps, ", ") or "(none)"))
    print("  build_deps         : " .. ((type(rec.build_deps) == "table" and #rec.build_deps > 0) and table.concat(rec.build_deps, ", ") or "(none)"))
    print("  runtime_dependents : " .. ((type(rec.runtime_dependents) == "table" and #rec.runtime_dependents > 0) and table.concat(rec.runtime_dependents, ", ") or "(none)"))
    print("  consume_dependents : " .. ((type(rec.consume_dependents) == "table" and #rec.consume_dependents > 0) and table.concat(rec.consume_dependents, ", ") or "(none)"))
    print("  build_dependents   : " .. ((type(rec.build_dependents) == "table" and #rec.build_dependents > 0) and table.concat(rec.build_dependents, ", ") or "(none)"))
    print("  digests            : recipe=" .. tostring(rec.content_hash or "?")
          .. (rec.derivation_key and ("  derivation=" .. tostring(rec.derivation_key):sub(1, 16)) or "")
          .. (rec.tree_digest and ("  tree=" .. tostring(rec.tree_digest):sub(1, 16)) or "")
          .. (rec.manifest_digest and ("  manifest=" .. tostring(rec.manifest_digest):sub(1, 16)) or "")
          .. (rec.override_sig and ("  override_sig=" .. tostring(rec.override_sig)) or ""))
    if rec.health and rec.health.status ~= "healthy" then
        print("  HEALTH (" .. tostring(rec.health.status) .. ") : " .. table.concat(rec.health.issues or {}, "; "))
    end
end

function M.print_dependency_tree(graphRes, opts)
    opts = opts or {}
    local showFiles = (opts.include_files == true)
    local dg = graphRes.dependency_graph
    print("=== Artifact Dependency & Structural Tree (" .. tostring(graphRes.store) .. ") ===")
    print(format_tree_node_line(graphRes.tree))
    if showFiles and graphRes.tree.files then
        M.print_file_tree(graphRes.tree.files, "  ")
    end
    local function render_children(children, prefix)
        for i, ch in ipairs(children or {}) do
            local last = (i == #children)
            local conn = last and "`-- " or "|-- "
            local nextPrefix = prefix .. (last and "    " or "|   ")
            print(prefix .. conn .. format_tree_node_line(ch))
            if showFiles and ch.files and not ch.shared_ref and not ch.missing then
                M.print_file_tree(ch.files, nextPrefix)
            end
            if ch.truncated then
                print(nextPrefix .. "`-- ... (truncated by --depth)")
            else
                render_children(ch.children, nextPrefix)
            end
        end
    end
    render_children(graphRes.tree.children, "")
    print("")
    print(string.format("Dependency Graph Summary: %d unique artifact(s), %d edge(s) (runtime_closure=%d, build_closure=%d, shared_diamonds=%d, missing=%d)",
        dg.node_count, dg.edge_count, dg.runtime_closure_count, dg.build_closure_count,
        #dg.shared_nodes, #dg.missing_nodes))
    if #dg.shared_nodes > 0 then
        print("  shared (diamond) nodes : " .. table.concat(dg.shared_nodes, ", "))
    end
    if #dg.missing_nodes > 0 then
        print("  MISSING nodes          : " .. table.concat(dg.missing_nodes, ", "))
    end
    print("  topological order      : " .. table.concat(dg.topo_order, " -> "))
end

-------------------------------------------------------------------------------
-- 3. Reverse Dependency Impact Tree (`gcpkg why` / `gcpkg rdeps`)
-------------------------------------------------------------------------------
function M.build_reverse_tree(snap, targetKey, opts)
    opts = opts or {}
    local includeRuntime = (opts.build_only ~= true)
    local includeConsume = (opts.build_only ~= true and opts.runtime_only ~= true)
    local includeBuild = (opts.runtime_only ~= true)
    local maxDepth = opts.depth
    local all = snap.all
    local rootM = all[targetKey]
    local visitedAll = {}

    local function build(k, edgeKind, depth, anc)
        local m = all[k]
        local rec = m and M.enrich_artifact(snap, m) or { key = k, name = k, missing = true }
        local node = {
            key = k,
            edge_kind = edgeKind,
            port = rec.name,
            version = rec.version,
            actual_version = rec.actual_version,
            mode = rec.mode,
            scope = rec.scope,
            profile_id = rec.profile_id,
            features = rec.features,
            active = rec.active,
            pinned = rec.pinned,
            leased = rec.leased,
            orphan = rec.orphan,
            dependents = {},
        }
        if anc[k] then node.cycle = true; return node end
        if maxDepth and depth >= maxDepth then return node end
        anc[k] = true
        if includeRuntime then
            for _, dk in ipairs(snap.runtime_rev[k] or {}) do
                visitedAll[dk] = true
                node.dependents[#node.dependents + 1] = build(dk, "runtime", depth + 1, anc)
            end
        end
        if includeConsume then
            for _, dk in ipairs((snap.consume_rev and snap.consume_rev[k]) or {}) do
                visitedAll[dk] = true
                node.dependents[#node.dependents + 1] = build(dk, "consume", depth + 1, anc)
            end
        end
        if includeBuild then
            for _, dk in ipairs(snap.build_rev[k] or {}) do
                visitedAll[dk] = true
                node.dependents[#node.dependents + 1] = build(dk, "build", depth + 1, anc)
            end
        end
        anc[k] = nil
        return node
    end

    local tree = build(targetKey, "target", 1, {})
    return {
        store = snap.store.root,
        target_key = targetKey,
        target = rootM and M.enrich_artifact(snap, rootM) or nil,
        total_dependents = #util.keys(visitedAll),
        dependent_keys = util.keys(visitedAll),
        tree = tree,
    }
end

function M.print_reverse_tree(res)
    print("=== Reverse Dependents (why is " .. tostring(res.target_key) .. " installed?) ===")
    local t = res.tree
    local flags = {}
    if t.active then flags[#flags + 1] = "ACTIVE" end
    if t.pinned then flags[#flags + 1] = "PINNED" end
    if t.leased then flags[#flags + 1] = "LEASED" end
    if t.orphan then flags[#flags + 1] = "ORPHAN" end
    local fstr = (#flags > 0) and (" [" .. table.concat(flags, ",") .. "]") or ""
    print(string.format("%s @%s  key=%s  mode=%s%s",
        tostring(t.port), tostring(t.version or "?"), tostring(t.key), tostring(t.mode or "?"), fstr))
    if #t.dependents == 0 then
        print("  (no installed artifacts depend on this key)")
        return
    end
    local function render(kids, pfx)
        for i, ch in ipairs(kids or {}) do
            local last = (i == #kids)
            local conn = last and "`-- " or "|-- "
            local nextPfx = pfx .. (last and "    " or "|   ")
            local b = {}
            if ch.active then b[#b + 1] = "ACTIVE" end
            if ch.pinned then b[#b + 1] = "PINNED" end
            if ch.leased then b[#b + 1] = "LEASED" end
            local bs = (#b > 0) and (" [" .. table.concat(b, ",") .. "]") or ""
            print(string.format("%s%s[used by %s] %s @%s  key=%s  mode=%s%s",
                pfx, conn, tostring(ch.edge_kind), tostring(ch.port),
                tostring(ch.version or "?"), tostring(ch.key), tostring(ch.mode or "?"), bs))
            render(ch.dependents, nextPfx)
        end
    end
    render(t.dependents, "")
    print(string.format("(%d transitive dependent artifact(s))", res.total_dependents))
end

-------------------------------------------------------------------------------
-- 4. Artifact-to-Artifact Diff (`gcpkg diff <keyA> <keyB>`)
-------------------------------------------------------------------------------
local function canon_val(v)
    if v == nil then return "<nil>" end
    if type(v) == "table" then return json.encode(v) end
    return tostring(v)
end

function M.diff_artifacts(stA, mA, stB, mB, opts)
    opts = opts or {}
    local fields = {
        "name", "version", "actual_version", "output_name", "mode", "scope", "portable",
        "hermetic", "install_state", "profile_id", "host_id",
        "features", "args", "defines", "override", "override_sig",
        "ext_opts", "external_origin", "content_hash",
        "derivation_key", "tree_digest", "manifest_digest",
        "runtime_deps", "consume_deps", "build_deps", "runtime_contracts",
        "binaries", "bin_map", "liveness_paths",
    }
    local diffs = {}
    for _, f in ipairs(fields) do
        local vA = mA[f]
        local vB = mB[f]
        local cA = canon_val(vA)
        local cB = canon_val(vB)
        if cA ~= cB then
            diffs[#diffs + 1] = { field = f, a = vA, b = vB }
        end
    end

    local fileDiff = nil
    if opts.include_files then
        local function collect_flat(st, m)
            local out = {}
            if is_safe_walk_prefix(st, m) and fs.isdir(m.prefix) then
                for _, rel in ipairs(fs.walk_files(m.prefix) or {}) do
                    local p = util.join(m.prefix, rel)
                    out[rel] = { size = fs.size(p) or 0, symlink = fs.is_symlink(p) }
                end
            end
            return out
        end
        local fA = collect_flat(stA, mA)
        local fB = collect_flat(stB, mB)
        local onlyA, onlyB, changed = {}, {}, {}
        for _, rel in ipairs(util.keys(fA)) do
            if not fB[rel] then
                onlyA[#onlyA + 1] = rel
            elseif fA[rel].size ~= fB[rel].size or fA[rel].symlink ~= fB[rel].symlink then
                changed[#changed + 1] = { path = rel, size_a = fA[rel].size, size_b = fB[rel].size }
            end
        end
        for _, rel in ipairs(util.keys(fB)) do
            if not fA[rel] then onlyB[#onlyB + 1] = rel end
        end
        fileDiff = { only_in_a = onlyA, only_in_b = onlyB, changed = changed }
    end

    return {
        a = { store = stA.root, key = mA.key, port = mA.name, version = mA.version, mode = mA.mode },
        b = { store = stB.root, key = mB.key, port = mB.name, version = mB.version, mode = mB.mode },
        identical_metadata = (#diffs == 0),
        diffs = diffs,
        file_diff = fileDiff,
    }
end

function M.print_diff(res)
    print("=== Artifact Diff ===")
    print("  A: " .. tostring(res.a.key) .. "  (" .. tostring(res.a.store) .. ")")
    print("  B: " .. tostring(res.b.key) .. "  (" .. tostring(res.b.store) .. ")")
    if res.identical_metadata then
        print("  Metadata: IDENTICAL")
    else
        print(string.format("  Metadata differences (%d):", #res.diffs))
        for _, d in ipairs(res.diffs) do
            print("    * " .. tostring(d.field) .. ":")
            print("        - A: " .. canon_val(d.a))
            print("        + B: " .. canon_val(d.b))
        end
    end
    if res.file_diff then
        local fd = res.file_diff
        print(string.format("  File differences: +%d only in B, -%d only in A, ~%d changed",
            #fd.only_in_b, #fd.only_in_a, #fd.changed))
        for _, p in ipairs(fd.only_in_a) do print("    - " .. p) end
        for _, p in ipairs(fd.only_in_b) do print("    + " .. p) end
        for _, c in ipairs(fd.changed) do
            print(string.format("    ~ %s (%s -> %s)", c.path, fmt_bytes(c.size_a), fmt_bytes(c.size_b)))
        end
    end
end

-------------------------------------------------------------------------------
-- 5. Reverse File / Binary / Library Ownership (`gcpkg owns <pattern>`)
-------------------------------------------------------------------------------
function M.find_owners(stores, pattern)
    local q = tostring(pattern or ""):lower()
    local hits = {}
    for _, st in ipairs(stores) do
        local all = store.all_manifests(st)
        for _, k in ipairs(util.keys(all)) do
            local m = all[k]
            local matched = {}
            if is_safe_walk_prefix(st, m) and fs.isdir(m.prefix) then
                for _, rel in ipairs(fs.walk_files(m.prefix) or {}) do
                    local full = util.join(m.prefix, rel)
                    if rel:lower():find(q, 1, true) or full:lower():find(q, 1, true) then
                        matched[#matched + 1] = { kind = "file", path = rel, full_path = full }
                    end
                end
            else
                if type(m.bin_map) == "table" then
                    for bname, bpath in pairs(m.bin_map) do
                        if tostring(bname):lower():find(q, 1, true) or tostring(bpath):lower():find(q, 1, true) then
                            matched[#matched + 1] = { kind = "bin_map", path = tostring(bname), full_path = tostring(bpath) }
                        end
                    end
                end
                for _, lp in ipairs(m.liveness_paths or {}) do
                    if tostring(lp):lower():find(q, 1, true) then
                        matched[#matched + 1] = { kind = "liveness", path = util.basename(lp), full_path = tostring(lp) }
                    end
                end
                for _, lib in ipairs(m.libs or {}) do
                    if tostring(lib):lower():find(q, 1, true) then
                        matched[#matched + 1] = { kind = "lib", path = tostring(lib), full_path = tostring(lib) }
                    end
                end
            end
            if #matched > 0 then
                hits[#hits + 1] = {
                    store = st.root,
                    key = k,
                    port = m.name,
                    version = m.version,
                    mode = m.mode,
                    scope = m.scope or "store",
                    matches = matched,
                }
            end
        end
    end
    return hits
end

-------------------------------------------------------------------------------
-- 6. Store Overview, Disk Usage, Pins Inspection & Cross-Store Diff
-------------------------------------------------------------------------------
local function dir_disk_usage(dirPath)
    if not dirPath or not fs.isdir(dirPath) then return 0, 0 end
    local bytes, files = 0, 0
    for _, rel in ipairs(fs.walk_files(dirPath) or {}) do
        local p = util.join(dirPath, rel)
        if not fs.is_symlink(p) then
            bytes = bytes + (fs.size(p) or 0)
            files = files + 1
        end
    end
    return bytes, files
end

function M.store_status(st)
    local snap = M.store_snapshot(st)
    local byScope, byProfile, byPort = {}, {}, {}
    local totalCount, orphanCount, brokenCount = 0, 0, 0
    local brokenKeys = {}
    for _, k in ipairs(util.keys(snap.all)) do
        totalCount = totalCount + 1
        local rec = M.enrich_artifact(snap, snap.all[k])
        local sc = rec.scope or "store"
        byScope[sc] = (byScope[sc] or 0) + 1
        local pr = rec.profile_id or "host"
        byProfile[pr] = (byProfile[pr] or 0) + 1
        local pn = rec.name or k
        byPort[pn] = (byPort[pn] or 0) + 1
        if rec.orphan then orphanCount = orphanCount + 1 end
        if not rec.health.ok then
            brokenCount = brokenCount + 1
            brokenKeys[#brokenKeys + 1] = { key = k, issues = rec.health.issues }
        end
    end
    local multiCoexistPorts = {}
    for _, pn in ipairs(util.keys(byPort)) do
        if byPort[pn] > 1 then
            multiCoexistPorts[#multiCoexistPorts + 1] = { port = pn, count = byPort[pn] }
        end
    end
    local disk = {}
    local totalBytes = 0
    for _, sub in ipairs({ "pkg", "cache", "build", "src", "logs", "manifest" }) do
        local b, f = dir_disk_usage(st[sub])
        disk[sub] = { bytes = b, files = f, human = fmt_bytes(b) }
        totalBytes = totalBytes + b
    end
    local danglingSlots, danglingPins = {}, {}
    for slot, key in pairs(snap.active_slots) do
        if not snap.all[key] then danglingSlots[#danglingSlots + 1] = { slot = slot, key = key } end
    end
    for pId, key in pairs(snap.store_pins) do
        if not snap.all[key] then danglingPins[#danglingPins + 1] = { port = pId, key = key } end
    end
    return {
        store = st.root,
        host_id = store.host_id(),
        total_artifacts = totalCount,
        distinct_ports = #util.keys(byPort),
        multi_coexisting_ports = multiCoexistPorts,
        by_scope = byScope,
        by_profile = byProfile,
        active_slots = #util.keys(snap.active_slots),
        store_pins = #util.keys(snap.store_pins),
        store_modes = #util.keys(config.read_modes(st)),
        store_providers = #util.keys(config.read_providers(st)),
        leased_count = #util.keys(snap.leased),
        orphan_count = orphanCount,
        broken_count = brokenCount,
        broken = brokenKeys,
        dangling_active_slots = danglingSlots,
        dangling_pins = danglingPins,
        disk = disk,
        total_bytes = totalBytes,
        total_human = fmt_bytes(totalBytes),
    }
end

function M.print_store_status(s)
    print("=== Store Status: " .. tostring(s.store) .. " ===")
    print("  host_id        : " .. tostring(s.host_id))
    print(string.format("  artifacts      : %d total across %d port(s) (%d port(s) with multiple coexisting variants)",
        s.total_artifacts, s.distinct_ports, #s.multi_coexisting_ports))
    print("  by scope       : " .. json.encode(s.by_scope))
    print("  by profile     : " .. json.encode(s.by_profile))
    print(string.format("  state          : active_slots=%d  pins=%d  modes=%d  providers=%d  leased=%d",
        s.active_slots, s.store_pins, s.store_modes, s.store_providers, s.leased_count))
    print(string.format("  health         : orphans=%d  broken=%d  dangling_slots=%d  dangling_pins=%d",
        s.orphan_count, s.broken_count, #s.dangling_active_slots, #s.dangling_pins))
    print("  disk usage     : total " .. tostring(s.total_human))
    for _, sub in ipairs({ "pkg", "cache", "build", "src", "logs", "manifest" }) do
        local d = s.disk[sub]
        print(string.format("    %-10s : %10s  (%d file(s))", sub .. "/", d.human, d.files))
    end
    if #s.multi_coexisting_ports > 0 then
        print("  coexisting multi-variant ports:")
        for _, item in ipairs(s.multi_coexisting_ports) do
            print(string.format("    - %-40s (%d variants)", item.port, item.count))
        end
    end
    if #s.broken > 0 then
        print("  BROKEN artifacts:")
        for _, b in ipairs(s.broken) do
            print("    ! " .. b.key .. ": " .. table.concat(b.issues, "; "))
        end
    end
end

function M.diff_stores(stA, stB)
    local allA = store.all_manifests(stA)
    local allB = store.all_manifests(stB)
    local onlyA, onlyB, shared = {}, {}, {}
    local portsA, portsB = {}, {}
    for _, k in ipairs(util.keys(allA)) do
        local pn = allA[k].name or k
        portsA[pn] = portsA[pn] or {}; portsA[pn][#portsA[pn] + 1] = k
        if allB[k] then shared[#shared + 1] = k else onlyA[#onlyA + 1] = k end
    end
    for _, k in ipairs(util.keys(allB)) do
        local pn = allB[k].name or k
        portsB[pn] = portsB[pn] or {}; portsB[pn][#portsB[pn] + 1] = k
        if not allA[k] then onlyB[#onlyB + 1] = k end
    end
    local variantDivergence = {}
    for _, pn in ipairs(util.keys(portsA)) do
        if portsB[pn] then
            local sA = table.concat(portsA[pn], ",")
            local sB = table.concat(portsB[pn], ",")
            if sA ~= sB then
                variantDivergence[#variantDivergence + 1] = { port = pn, keys_a = portsA[pn], keys_b = portsB[pn] }
            end
        end
    end
    return {
        store_a = stA.root,
        store_b = stB.root,
        shared_keys = shared,
        only_in_a = onlyA,
        only_in_b = onlyB,
        variant_divergence = variantDivergence,
        config_diff = {
            providers_a = config.read_providers(stA),
            providers_b = config.read_providers(stB),
            modes_a = config.read_modes(stA),
            modes_b = config.read_modes(stB),
            pins_a = config.read_pins(stA),
            pins_b = config.read_pins(stB),
        },
    }
end

-------------------------------------------------------------------------------
-- 7. Planned DAG Explanation & Tree Formatter (`gcpkg explain` / `--dry-run`)
-------------------------------------------------------------------------------
function M.print_explained_plan(sim, opts)
    opts = opts or {}
    local reuseCnt, buildCnt, hostMutCnt = 0, 0, 0
    for _, r in ipairs(sim.order or {}) do
        if r.status == "REUSE" or r.status == "REUSE_PINNED" then
            reuseCnt = reuseCnt + 1
        else
            buildCnt = buildCnt + 1
            if r.mutates_host then hostMutCnt = hostMutCnt + 1 end
        end
    end
    print(string.format("=== Planned 4-Tuple DAG (%d node(s): %d REUSE, %d BUILD_NEW, %d HOST-MUTATING) ===",
        #(sim.order or {}), reuseCnt, buildCnt, hostMutCnt))
    for i, r in ipairs(sim.order or {}) do
        local featStr = (type(r.features) == "table" and #r.features > 0) and ("[" .. table.concat(r.features, ",") .. "]") or ""
        local hostTag = r.mutates_host and " [MUTATES_HOST]" or ""
        local ksTag = (r.key_state and r.key_state ~= "EXACT") and (" (" .. tostring(r.key_state) .. ")") or ""
        print(string.format("%2d. [%-12s] %s @%s mode=%s%s profile=%s -> key=%s%s%s",
            i, tostring(r.status), tostring(r.port_id), tostring(r.version),
            tostring(r.mode), featStr, tostring(r.profile_id), tostring(r.predicted_key), ksTag, hostTag))
        if r.selected_by and r.selected_by ~= "" then
            print("       selected_by: " .. tostring(r.selected_by)
                  .. (r.override_sig and r.override_sig ~= "" and ("  override_sig=" .. tostring(r.override_sig)) or ""))
        end
        for _, note in ipairs(r.mismatch_notes or {}) do
            print("       note       : " .. tostring(note))
        end
    end
    if opts.show_tree then
        print("")
        print("--- Planned Dependency Tree ---")
        local expanded = {}
        local function render(nid, edgeKind, pfx, isLast, isRoot)
            local entry = sim.by_node_id[nid]
            if not entry then return end
            local r = entry.row
            local conn = isRoot and "" or (isLast and "`-- " or "|-- ")
            local nextPfx = isRoot and "" or (pfx .. (isLast and "    " or "|   "))
            local et = isRoot and "" or ("[" .. edgeKind .. "] ")
            local sh = expanded[nid] and " [SHARED]" or ""
            print(string.format("%s%s%s[%s] %s @%s mode=%s key=%s%s",
                pfx, conn, et, tostring(r.status), tostring(r.port_id), tostring(r.version),
                tostring(r.mode), tostring(r.predicted_key), sh))
            if expanded[nid] then return end
            expanded[nid] = true
            local kids = {}
            for _, dk in ipairs(r.runtime_deps or {}) do kids[#kids + 1] = { id = dk, kind = "runtime" } end
            for _, dk in ipairs(r.consume_deps or {}) do kids[#kids + 1] = { id = dk, kind = "consume" } end
            for _, dk in ipairs(r.build_deps or {}) do kids[#kids + 1] = { id = dk, kind = "build" } end
            for idx, k in ipairs(kids) do
                render(k.id, k.kind, nextPfx, idx == #kids, false)
            end
        end
        for _, rid in ipairs(sim.roots or {}) do
            render(rid, "root", "", true, true)
        end
    end
end

-------------------------------------------------------------------------------
-- 8. Full-Visibility Store Audit: Commands, Typed Directories, Permissions,
--    and Operation Safety (`gcpkg audit [all|bins|dirs|perms|safety]`, Boundary #87)
-------------------------------------------------------------------------------
local function format_list_cell(v)
    if v == nil then return "-" end
    if type(v) == "string" then return v == "" and "-" or v end
    if type(v) == "boolean" then return v and "yes" or "no" end
    if type(v) == "table" then
        if #v == 0 then return "-" end
        local parts = {}
        for _, item in ipairs(v) do parts[#parts + 1] = tostring(item) end
        return table.concat(parts, ",")
    end
    return tostring(v)
end

-- 8.1 Audit ALL managed executable commands (`store` vs `system` + owning port/key/host_target).
function M.audit_bins(st)
    local snap = M.store_snapshot(st)
    local rows = {}
    local storeCount, systemCount = 0, 0
    local keys = util.keys(snap.all)
    table.sort(keys, function(a, b)
        local ma, mb = snap.all[a], snap.all[b]
        if (ma.name or "") ~= (mb.name or "") then return (ma.name or "") < (mb.name or "") end
        return a < b
    end)

    for _, k in ipairs(keys) do
        local m = snap.all[k]
        local seenCmd = {}
        local function add_bin(cmdName, entryPath, explicitTarget)
            if not cmdName or cmdName == "" then return end
            local dedup = cmdName .. "\0" .. tostring(entryPath or "")
            if seenCmd[dedup] then return end
            seenCmd[dedup] = true

            local linkTarget = explicitTarget
            if (not linkTarget or linkTarget == "") and entryPath and fs.is_symlink(entryPath) then
                linkTarget = fs.readlink(entryPath) or fs.realpath(entryPath)
            end
            local isSystem = (m.scope == "system")
            if not isSystem and linkTarget and linkTarget ~= "" and util.isabs(linkTarget) then
                if st and st.pkg and not is_inside_dir(linkTarget, st.pkg) then
                    isSystem = true
                end
            end
            if not isSystem and entryPath and util.isabs(entryPath) then
                if st and st.pkg and not is_inside_dir(entryPath, st.pkg) then
                    isSystem = true
                end
            end

            local hostTarget = nil
            if isSystem then
                hostTarget = linkTarget
                    or (type(m.bin_map) == "table" and m.bin_map[cmdName])
                    or m.external_origin
                    or entryPath
                systemCount = systemCount + 1
            else
                storeCount = storeCount + 1
            end

            local channel = nil
            if type(m.host_provenance) == "table" then
                channel = m.host_provenance.channel or m.host_provenance.ownership
            end

            rows[#rows + 1] = {
                command = cmdName,
                source = isSystem and "system" or "store",
                port = m.name or k,
                version = m.actual_version or m.version or "",
                key = k,
                mode = m.mode or "source",
                scope = m.scope or "store",
                channel = channel,
                path = entryPath,
                host_target = hostTarget,
                active = (snap.active_slots[m.name] == k),
            }
        end

        -- 1) Explicit `bin_map` (`cmd -> target`)
        if type(m.bin_map) == "table" then
            for _, cmdName in ipairs(util.keys(m.bin_map)) do
                local target = m.bin_map[cmdName]
                local slotBin = (m.prefix and m.prefix ~= "") and util.join(m.prefix, "bin", cmdName) or target
                add_bin(cmdName, slotBin, target)
            end
        end

        -- 2) Declared `m.binaries` entries (directories or direct executable paths)
        local binDirs = {}
        local seenDir = {}
        if type(m.binaries) == "table" then
            for _, b in ipairs(m.binaries) do
                if type(b) == "string" and b ~= "" then
                    local fullB = util.isabs(b) and b or (m.prefix and util.join(m.prefix, b) or b)
                    if fs.isdir(fullB) then
                        if not seenDir[fullB] then seenDir[fullB] = true; binDirs[#binDirs + 1] = fullB end
                    elseif fs.isfile(fullB) or fs.is_symlink(fullB) then
                        add_bin(util.basename(fullB), fullB, nil)
                    else
                        -- Pure binary name declared by manifest
                        if not b:find("/", 1, true) and not b:find("\\", 1, true) then
                            local cand = (m.prefix and m.prefix ~= "") and util.join(m.prefix, "bin", b) or b
                            add_bin(b, cand, type(m.bin_map) == "table" and m.bin_map[b] or nil)
                        end
                    end
                end
            end
        end

        -- 3) Standard `<prefix>/bin` directory scan
        if m.prefix and m.prefix ~= "" then
            local stdBin = util.join(m.prefix, "bin")
            if fs.isdir(stdBin) and not seenDir[stdBin] then
                seenDir[stdBin] = true
                binDirs[#binDirs + 1] = stdBin
            end
        end

        for _, d in ipairs(binDirs) do
            local entries = fs.listdir(d) or {}
            table.sort(entries)
            for _, fname in ipairs(entries) do
                local fullP = util.join(d, fname)
                if not fs.isdir(fullP) then
                    if fs.is_symlink(fullP) or fs.is_executable(fullP) or fname:match("%.exe$") or fname:match("%.cmd$") or fname:match("%.bat$") then
                        add_bin(fname, fullP, nil)
                    end
                end
            end
        end

        -- 4) Executable port with `run_entry` (`share/gcpkg/run.lua`)
        if m.executable == true and m.run_entry then
            local cmdAlias = util.basename(m.name or k)
            add_bin(cmdAlias .. " (gcpkg run)", util.join(m.prefix or "", m.run_entry), nil)
        end
    end

    table.sort(rows, function(a, b)
        if a.source ~= b.source then return a.source < b.source end
        if a.command ~= b.command then return a.command < b.command end
        return a.port < b.port
    end)

    local execMod = require("gcpkg.exec")
    for _, m in pairs(snap.all or {}) do
        execMod.register_manifest_executables(m)
    end
    local registeredFullPaths = execMod.list_allowed_exec()

    return {
        store = st.root,
        store_id = snap.store_id,
        total = #rows,
        store_count = storeCount,
        system_count = systemCount,
        commands = rows,
        registered_full_paths = registeredFullPaths,
        allowlist_enforced = execMod.is_allowlist_enforced(),
    }
end

-- 8.2 Audit ALL types of managed directories (Store infrastructure + per-artifact typed dirs).
function M.audit_dirs(st)
    local snap = M.store_snapshot(st)
    local storeDirs = {}
    local function add_store_dir(kind, p, desc)
        if not p or p == "" then return end
        storeDirs[#storeDirs + 1] = {
            category = kind,
            source = "store",
            port = "<store>",
            key = "-",
            path = p,
            exists = fs.isdir(p),
            description = desc,
        }
    end
    add_store_dir("store_root", st.root, "Store root directory")
    add_store_dir("store_pkg", st.pkg, "Immutable installed artifact outputs (pkg/<output_key>)")
    add_store_dir("store_manifest", st.manifest, "Committed artifact manifests (manifest/<output_key>.json)")
    add_store_dir("store_cache", st.cache, "Downloaded source archives & registry cache")
    add_store_dir("store_src", st.src, "Extracted source trees")
    add_store_dir("store_build", st.build, "Ephemeral out-of-tree build directories")
    add_store_dir("store_logs", st.logs, "Build and multi-port run logs")
    add_store_dir("store_work", st.work, "Transactional staging/probe work directories")
    local stateDir = st.state or util.join(st.root, ".gcpkg")
    add_store_dir("store_meta", stateDir, "Store metadata (.gcpkg/)")
    add_store_dir("store_transactions", st.transactions or util.join(stateDir, "transactions"), "Transaction commit records")
    add_store_dir("store_provenance", st.provenance or util.join(stateDir, "provenance"), "Append-only build provenance records")
    add_store_dir("store_derivations", st.derivations or util.join(stateDir, "derivations"), "Derivation identity metadata")
    add_store_dir("store_leases", st.leases or util.join(stateDir, "leases"), "Active runtime leases")

    local artifactDirs = {}
    local byTypeCounts = {}
    local function add_art_dir(cat, m, p, existsOverride)
        if type(p) ~= "string" or p == "" then return end
        local full = util.isabs(p) and p or (m.prefix and util.join(m.prefix, p) or p)
        local isSystem = (m.scope == "system") or (st.pkg and not is_inside_dir(full, st.pkg))
        byTypeCounts[cat] = (byTypeCounts[cat] or 0) + 1
        local ex
        if existsOverride ~= nil then
            ex = existsOverride
        elseif is_inside_dir(full, st.root) then
            ex = fs.isdir(full) or fs.exists(full)
        else
            -- Never probe undeclared parent host directories (e.g. /usr/bin) outside --store!
            ex = fs.exists(full)
        end
        artifactDirs[#artifactDirs + 1] = {
            category = cat,
            source = isSystem and "system" or "store",
            port = m.name or m.key,
            key = m.key,
            mode = m.mode or "source",
            path = full,
            exists = ex,
        }
    end

    local keys = util.keys(snap.all)
    table.sort(keys)
    for _, k in ipairs(keys) do
        local m = snap.all[k]
        local seen = {}
        local function add_unique(cat, p, existsOverride)
            if not p or p == "" then return end
            local full = util.isabs(p) and p or (m.prefix and util.join(m.prefix, p) or p)
            local sig = cat .. "\0" .. full
            if seen[sig] then return end
            seen[sig] = true
            add_art_dir(cat, m, full, existsOverride)
        end

        if m.prefix and m.prefix ~= "" then
            add_unique("prefix", m.prefix)
            -- Only the microkernel's own behavior directory (`share/gcpkg`) is known to the microkernel;
            -- all domain-specific typed directories come strictly from manifest declarations (Red Line 1).
            local behDir = util.join(m.prefix, "share", "gcpkg")
            if fs.isdir(behDir) then add_unique("behavior", behDir, true) end
        end
        for _, d in ipairs(m.binaries or {}) do
            if type(d) == "string" and d ~= "" then
                if is_inside_dir(d, st.root) then
                    local dp = fs.isdir(d) and d or util.dirname(d)
                    if dp and dp ~= "" and dp ~= "." then add_unique("binaries", dp) end
                else
                    add_unique("binaries", d, fs.exists(d))
                end
            end
        end
        for _, d in ipairs(m.includes or {}) do add_unique("includes", d) end
        for _, d in ipairs(m.libdirs or {}) do add_unique("libdirs", d) end
        if type(m.typed_dirs) == "table" then
            for _, cat in ipairs(util.keys(m.typed_dirs)) do
                local list = m.typed_dirs[cat]
                if type(list) == "table" then
                    for _, d in ipairs(list) do add_unique(cat, d) end
                elseif type(list) == "string" then
                    add_unique(cat, list)
                end
            end
        end
        if m.scope == "system" then
            if m.external_origin and m.external_origin ~= "" then
                add_unique("external_binding", m.external_origin, fs.exists(m.external_origin))
            end
            for _, lp in ipairs(m.liveness_paths or {}) do
                if type(lp) == "string" and lp ~= "" then
                    -- Record exact declared liveness path (NEVER probe undeclared parent host dir like /usr/bin!)
                    add_unique("external_binding", lp, fs.exists(lp))
                end
            end
        end
    end

    return {
        store = st.root,
        store_id = snap.store_id,
        store_dirs = storeDirs,
        artifact_dirs = artifactDirs,
        type_counts = byTypeCounts,
        total_store_dirs = #storeDirs,
        total_artifact_dirs = #artifactDirs,
    }
end

-- 8.3 Audit COMPLETE permissions table for all managed content.
function M.audit_perms(st)
    local snap = M.store_snapshot(st)
    local storePol = config.read_policy(st) or {}
    local rows = {}
    local keys = util.keys(snap.all)
    table.sort(keys, function(a, b)
        local ma, mb = snap.all[a], snap.all[b]
        if (ma.name or "") ~= (mb.name or "") then return (ma.name or "") < (mb.name or "") end
        return a < b
    end)

    for _, k in ipairs(keys) do
        local m = snap.all[k]
        local decl = type(m.permissions) == "table" and m.permissions or {}
        local eff = type(m.effective_permissions) == "table" and next(m.effective_permissions) ~= nil
                    and m.effective_permissions or nil
        local policyViolation = nil
        if not eff then
            local okS, res = pcall(sandbox.synthesize_permissions, decl, storePol, nil, { owner_id = m.name })
            if okS then
                eff = res
            else
                policyViolation = tostring(res)
                eff = {
                    exec = (decl.exec ~= false),
                    net = (decl.net == true),
                    host_mutate = (decl.host_mutate == true),
                    fs_read = decl.fs_read,
                    fs_write = decl.fs_write,
                    host_caps = decl.host_caps or {},
                    secrets = decl.secrets or {},
                    env_read = decl.env_read,
                    isolation = decl.isolation,
                    allow_external_symlink = (decl.allow_external_symlink == true),
                    unrestricted_read = (decl.fs_read == "*"),
                }
            end
        end
        local risk = safety.assess_node_safety({
            port_id = m.name or k,
            key = k,
            mode = m.mode or "source",
            scope = m.scope or "store",
            mutates_host = (eff.host_mutate == true) or (m.mutates_host == true),
            effective_permissions = eff,
        })
        rows[#rows + 1] = {
            port = m.name or k,
            key = k,
            version = m.actual_version or m.version or "",
            mode = m.mode or "source",
            scope = m.scope or "store",
            isolation = eff.isolation or "subprocess",
            exec = (eff.exec ~= false),
            net = (eff.net == true),
            host_mutate = (eff.host_mutate == true),
            fs_read = eff.fs_read or {},
            fs_write = eff.fs_write or {},
            host_caps = eff.host_caps or {},
            secrets = eff.secrets or {},
            env_read = eff.env_read or {},
            allow_external_symlink = (eff.allow_external_symlink == true),
            unrestricted_read = (eff.unrestricted_read == true),
            is_authorized_channel = (eff.is_authorized_channel == true),
            policy_violation = policyViolation,
            risk_level = risk.risk_level,
            risk_reasons = risk.reasons,
        }
    end

    return {
        store = st.root,
        store_id = snap.store_id,
        total = #rows,
        permissions = rows,
    }
end

-- 8.4 Static Safety Audit of Store content.
function M.audit_safety(st)
    local permsReport = M.audit_perms(st)
    local counts = { LOW = 0, MEDIUM = 0, HIGH = 0, CRITICAL = 0 }
    local flagged = {}
    for _, row in ipairs(permsReport.permissions) do
        counts[row.risk_level] = (counts[row.risk_level] or 0) + 1
        if row.risk_level ~= "LOW" or row.policy_violation then
            flagged[#flagged + 1] = {
                port = row.port,
                key = row.key,
                mode = row.mode,
                scope = row.scope,
                risk_level = row.risk_level,
                policy_violation = row.policy_violation,
                reasons = row.risk_reasons,
            }
        end
    end
    return {
        store = st.root,
        store_id = permsReport.store_id,
        total = permsReport.total,
        counts = counts,
        flagged = flagged,
    }
end

function M.print_audit_bins(rep)
    print(string.format("=== Managed Executable Commands [store: %s] (%d total: %d store, %d system) ===",
        tostring(rep.store), rep.total, rep.store_count, rep.system_count))
    if rep.total == 0 then
        print("  (none)")
        return
    end
    print(string.format("  %-24s %-8s %-34s %-10s %s", "COMMAND", "SOURCE", "PORT", "MODE", "LOCATION / HOST TARGET"))
    print("  " .. string.rep("-", 110))
    for _, r in ipairs(rep.commands) do
        local loc = (r.source == "system")
            and ("HOST=" .. tostring(r.host_target or "?") .. "  (via " .. tostring(r.port) .. " [" .. tostring(r.key) .. "])")
            or tostring(r.path or "")
        print(string.format("  %-24s %-8s %-34s %-10s %s",
            tostring(r.command), tostring(r.source):upper(), tostring(r.port), tostring(r.mode), loc))
    end
    if type(rep.registered_full_paths) == "table" and #rep.registered_full_paths > 0 then
        print(string.format("  [C++20 Registered Full-Path Executable Allowlist: %d path(s), strict_enforced=%s]",
            #rep.registered_full_paths, tostring(rep.allowlist_enforced == true)))
        for _, item in ipairs(rep.registered_full_paths) do
            print(string.format("    %-8s %-34s %s", tostring(item.source):upper(), tostring(item.owner), tostring(item.path)))
        end
    end
end

function M.print_audit_dirs(rep)
    print(string.format("=== Managed Directories [store: %s] (%d store dirs, %d artifact typed dirs) ===",
        tostring(rep.store), rep.total_store_dirs, rep.total_artifact_dirs))
    print("  [Store Infrastructure Directories]")
    for _, d in ipairs(rep.store_dirs) do
        print(string.format("    %-20s %-6s %s  (%s)",
            d.category, d.exists and "OK" or "ABSENT", d.path, d.description or ""))
    end
    if #rep.artifact_dirs > 0 then
        print("  [Artifact Typed Directories]")
        print(string.format("    %-18s %-8s %-34s %s", "TYPE", "SOURCE", "PORT", "PATH"))
        print("    " .. string.rep("-", 104))
        for _, d in ipairs(rep.artifact_dirs) do
            print(string.format("    %-18s %-8s %-34s %s%s",
                d.category, tostring(d.source):upper(), tostring(d.port), d.path,
                d.exists and "" or " [MISSING]"))
        end
    end
end

function M.print_audit_perms(rep)
    print(string.format("=== Complete Managed Permissions Table [store: %s] (%d artifact(s)) ===",
        tostring(rep.store), rep.total))
    if rep.total == 0 then
        print("  (none)")
        return
    end
    print(string.format("  %-32s %-8s %-7s %-10s %-4s %-4s %-6s %-6s %-6s %s",
        "PORT", "MODE", "SCOPE", "ISOLATION", "EXEC", "NET", "HMUT", "EXTSYM", "RISK", "FS_READ / FS_WRITE / HOST_CAPS"))
    print("  " .. string.rep("-", 132))
    for _, r in ipairs(rep.permissions) do
        local details = {}
        local fr = format_list_cell(r.fs_read)
        if fr ~= "-" then details[#details + 1] = "read=" .. fr end
        local fw = format_list_cell(r.fs_write)
        if fw ~= "-" then details[#details + 1] = "write=" .. fw end
        local hc = format_list_cell(r.host_caps)
        if hc ~= "-" then details[#details + 1] = "caps=" .. hc end
        local sc = format_list_cell(r.secrets)
        if sc ~= "-" then details[#details + 1] = "secrets=" .. sc end
        if r.unrestricted_read then details[#details + 1] = "UNRESTRICTED_READ" end
        if r.policy_violation then details[#details + 1] = "VIOLATION:" .. r.policy_violation end
        print(string.format("  %-32s %-8s %-7s %-10s %-4s %-4s %-6s %-6s %-6s %s",
            tostring(r.port), tostring(r.mode), tostring(r.scope), tostring(r.isolation),
            r.exec and "yes" or "no", r.net and "yes" or "no",
            r.host_mutate and "yes" or "no", r.allow_external_symlink and "yes" or "no",
            tostring(r.risk_level), #details > 0 and table.concat(details, " | ") or "(store-only)"))
    end
end

function M.print_audit_safety(rep)
    print(string.format("=== Operation Safety Audit [store: %s] (LOW=%d MEDIUM=%d HIGH=%d CRITICAL=%d) ===",
        tostring(rep.store), rep.counts.LOW or 0, rep.counts.MEDIUM or 0,
        rep.counts.HIGH or 0, rep.counts.CRITICAL or 0))
    if #rep.flagged == 0 then
        print("  All installed artifacts are strictly Store-isolated (LOW risk).")
        return
    end
    for _, f in ipairs(rep.flagged) do
        print(string.format("  [%-8s] %s (mode=%s, scope=%s, key=%s)",
            tostring(f.risk_level), tostring(f.port), tostring(f.mode), tostring(f.scope), tostring(f.key)))
        if f.policy_violation then
            print("             POLICY VIOLATION: " .. tostring(f.policy_violation))
        end
        for _, reason in ipairs(f.reasons or {}) do
            print("             - " .. tostring(reason))
        end
    end
end

return M
