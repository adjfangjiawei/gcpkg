-- Pure logic build & deep formal verification for plugins/workspace (zero static values in Lua).
local util = require("gcpkg.util")

local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

local function load_templates(ctx)
    if type(ctx.read_yaml) == "function" then
        for _, f in ipairs(declared_files(ctx)) do
            if type(f) == "string" and f:match("%.yaml$") then return ctx.read_yaml(f) or {} end
        end
    end
    return {}
end

local function seed_files(fs, rootDir, fileMap)
    for rel, content in pairs(fileMap or {}) do
        local full = util.join(rootDir, rel)
        fs.mkdirs(util.dirname(full))
        fs.write(full, content)
    end
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx), locked = true }
    end,
    build = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local entry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        return { plugin_entry = entry }
    end,
    formal_install = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local entry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", entry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = entry }
    end,
    formal_verify = function(vctx)
        local tmpl = load_templates(vctx)
        local fv = tmpl.formal_verify or {}

        -- 1. Nested 3-level workspace loading, inheritance, VisibilityClosure & DAG -> build.ninja + compdb!
        seed_files(vctx.fs, fv.root_dir, fv.nested_files)
        local wsTree = vctx.api.load_workspace_tree(fv.root_dir)
        vctx.check(#wsTree.order == 5,
            "workspace.load_workspace_tree: recursively loads 3-level nested workspaces (5 nodes)",
            "count=" .. tostring(#wsTree.order))

        local dag = vctx.api.solve_unified_dag(wsTree, {}, {
            build_dir = util.join(fv.root_dir, ".gcpkg", "build"),
            install_prefix = util.join(fv.root_dir, ".gcpkg", "install"),
            target_facts = vctx.target_facts,
        })
        vctx.check(#dag.targets == 3,
            "workspace.solve_unified_dag: topologically orders all 3 targets across nested workspaces",
            "count=" .. tostring(#dag.targets))
        local cliT = dag.by_id["apps/cli:cli"]
        local cliHasMathDef = cliT and util.contains(cliT.defines or {}, "MATH_PUBLIC_DEFINE=1")
        local cliHasRootDef = cliT and util.contains(cliT.defines or {}, "ROOT_INHERITED=1")
        local cliHasSecretDef = cliT and util.contains(cliT.defines or {}, "SECRET_DETAIL_DEFINE=1")
        vctx.check(cliHasMathDef and cliHasRootDef and (not cliHasSecretDef),
            "workspace.solve_unified_dag: enforces VisibilityClosure (inherits root & direct public defines; blocks private transitive detail define)",
            "math=" .. tostring(cliHasMathDef) .. " root=" .. tostring(cliHasRootDef) .. " secret=" .. tostring(cliHasSecretDef))

        -- Generate build.ninja + configure-time compile_commands.json directly from DAG!
        local genRes = vctx.api.generate_from_dag(dag, vctx.scope, {
            cc = fv.sample_cc,
            cxx = fv.sample_cxx,
            ar = fv.sample_ar,
            write_root_compdb = true,
            write_clangd = true,
        })
        vctx.check(type(genRes) == "table" and vctx.fs.isfile(genRes.build_ninja)
            and vctx.fs.isfile(genRes.root_compdb) and genRes.compdb_count == 3,
            "workspace.generate_from_dag: produces build.ninja + upfront compile_commands.json (3 TUs, 0 compilation)",
            "count=" .. tostring(genRes and genRes.compdb_count))

        -- 2. Negative: recursive workspace cycle -> E_WORKSPACE_CYCLE
        seed_files(vctx.fs, fv.cycle_dir, fv.cycle_files)
        local okCyc, errCyc = pcall(vctx.api.load_workspace_tree, fv.cycle_dir)
        vctx.check((not okCyc) and tostring(errCyc):find(fv.expect_cycle_code, 1, true) ~= nil,
            "workspace.load_workspace_tree: rejects cyclic nested workspaces with E_WORKSPACE_CYCLE", tostring(errCyc))

        -- 3. Negative: invalid/missing member -> E_WORKSPACE_INVALID_MEMBER
        seed_files(vctx.fs, fv.bad_member_dir, fv.bad_member_files)
        local okBad, errBad = pcall(vctx.api.load_workspace_tree, fv.bad_member_dir)
        vctx.check((not okBad) and tostring(errBad):find(fv.expect_invalid_member_code, 1, true) ~= nil,
            "workspace.load_workspace_tree: rejects missing member with E_WORKSPACE_INVALID_MEMBER", tostring(errBad))

        -- 4. Negative: duplicate canonical target ID -> E_WORKSPACE_DUPLICATE_TARGET
        seed_files(vctx.fs, fv.dup_target_dir, fv.dup_target_files)
        local okDup, errDup = pcall(vctx.api.load_workspace_tree, fv.dup_target_dir)
        vctx.check((not okDup) and tostring(errDup):find(fv.expect_dup_target_code, 1, true) ~= nil,
            "workspace.load_workspace_tree: rejects duplicate target ID with E_WORKSPACE_DUPLICATE_TARGET", tostring(errDup))
    end,
}
