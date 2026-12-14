-- Pure logic build & deep formal verification script for plugins/acquire/7zip-archive.
-- ZERO static values hardcoded in Lua: reads all configuration & test vectors from features.yaml + facts.yaml!
local util = require("gcpkg.util")

local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

local function load_facts(ctx)
    if type(ctx.read_yaml) == "function" then
        for _, f in ipairs(declared_files(ctx)) do
            if type(f) == "string" and f:match("%.yaml$") then
                return ctx.read_yaml(f) or {}
            end
        end
    end
    return {}
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,

    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,

    formal_install = function(ctx)
        local facts = load_facts(ctx)
        local backingId = facts.backing_port
        local dep = backingId and ctx.dep(backingId) or nil
        if not dep then
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id) .. " requires installed " .. tostring(backingId))
        end
        local binPath = nil
        if type(dep.bin_map) == "table" then
            for _, bName in ipairs(facts.binary_names or {}) do
                if dep.bin_map[bName] then binPath = dep.bin_map[bName]; break end
            end
        end
        if not binPath and type(dep.binaries) == "table" and #dep.binaries > 0 then
            local firstName = (facts.binary_names or {})[1]
            if firstName then binPath = util.join(dep.binaries[1], firstName) end
        end
        if not binPath then
            error("E_HOST_TOOL_FORBIDDEN: backing binary missing from installed " .. tostring(backingId))
        end

        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        ctx.intent.record("capability.bind", backingId, {
            tool = binPath,
            backing_mode = dep.mode,
            backing_scope = dep.scope,
        }, "ok")
        return {
            scope = "store",
            portable = true,
            plugin_entry = pluginEntry,
        }
    end,

    -- Deep behavioral & adversarial verification against the REAL installed `plugin.lua`!
    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local cases = facts.formal_verify_cases or {}
        local extractCalls = 0
        local outFlag = tostring(facts.output_dir_flag)

        local function run_positive(caseName, c)
            if type(c) ~= "table" then return end
            vctx.set_capture_handler(function()
                return c.slt_stdout or "", tonumber(c.slt_exit_code) or 0
            end)
            vctx.set_exec_handler(function(argv)
                extractCalls = extractCalls + 1
                local targetDir = nil
                for _, a in ipairs(argv or {}) do
                    if type(a) == "string" and a:sub(1, #outFlag) == outFlag then
                        targetDir = a:sub(#outFlag + 1)
                        break
                    end
                end
                vctx.check(targetDir ~= nil and targetDir ~= "", caseName .. ": extract target dir present", targetDir)
                for _, f in ipairs(c.extracted_files or {}) do
                    vctx.fs.write(util.join(targetDir, f.rel), f.content or "")
                end
                for _, sl in ipairs(c.extracted_symlinks or {}) do
                    vctx.fs.symlink(sl.target, util.join(targetDir, sl.rel))
                end
                return 0
            end)
            local ok, err = pcall(vctx.api.extract, c.archive, c.dest, c.strip, {})
            vctx.check(ok, caseName .. ": valid archive extracts cleanly", err)
            for _, rel in ipairs(c.expect_files or {}) do
                local full = util.join(c.dest, rel)
                vctx.check(vctx.fs.exists(full), caseName .. ": expected output exists", full)
            end
            -- Ensure no staging directory residue remains inside dest!
            local prefix = tostring(facts.stage_dir_prefix)
            for _, child in ipairs(vctx.fs.listdir(c.dest) or {}) do
                vctx.check(child:sub(1, #prefix) ~= prefix, caseName .. ": staging dir cleaned up", child)
            end
        end

        run_positive("valid_strip1", cases.valid_strip1)
        run_positive("valid_strip0", cases.valid_strip0)

        -- Adversarial negative cases: EVERY ONE MUST fail BEFORE `7z x` is ever invoked!
        for _, adv in ipairs(cases.adversarial_reject or {}) do
            local callsBefore = extractCalls
            vctx.set_capture_handler(function()
                return adv.slt_stdout or "", tonumber(adv.slt_exit_code) or 0
            end)
            vctx.set_exec_handler(function()
                extractCalls = extractCalls + 1
                return 0
            end)
            local opts = {}
            if adv.max_bytes then opts.max_bytes = adv.max_bytes end
            if adv.max_files then opts.max_files = adv.max_files end
            local ok, err = pcall(vctx.api.extract, adv.archive, adv.dest, 1, opts)
            vctx.check(not ok, "adversarial[" .. tostring(adv.id) .. "]: blocked", err)
            vctx.check(tostring(err):find(tostring(adv.expect_error), 1, true) ~= nil,
                "adversarial[" .. tostring(adv.id) .. "]: expected error code", tostring(err))
            vctx.check(extractCalls == callsBefore,
                "adversarial[" .. tostring(adv.id) .. "]: blocked BEFORE extract exec", tostring(extractCalls - callsBefore))
        end
    end,
}
