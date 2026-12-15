-- tests/test_ac020_to_069_core.lua
-- Executable acceptance test suite covering AC-020..AC-069 & AC-099 with BOTH
-- positive functional proofs and adversarial negative/tamper proofs.
-- All temporary files live strictly inside `/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-core/`.

local repoRoot = _G.__GCPKG_REPO_ROOT or "/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb"

local pass, fail = 0, 0
local failMsgs = {}
local function check(name, cond, detail)
    if cond then
        pass = pass + 1
    else
        fail = fail + 1
        local msg = "FAIL: " .. name .. (detail and (" :: " .. tostring(detail)) or "")
        failMsgs[#failMsgs + 1] = msg
        print(msg)
    end
end

local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local yaml = require("gcpkg.yaml")
local paths = require("gcpkg.paths")
local config = require("gcpkg.config")
local version = require("gcpkg.version")
local features = require("gcpkg.features")
local abi = require("gcpkg.abi")
local store = require("gcpkg.store")
local bus = require("gcpkg.bus")
local graph = require("gcpkg.graph")
local port = require("gcpkg.port")
local plugins = require("gcpkg.plugins")
local sandbox = require("gcpkg.sandbox")
local sys = gcpkg.sys

local BASE = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/ac-core/run_" .. tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
paths.configure(BASE)
fs.mkdirs(BASE)

local function write_port(root, relId, files)
    local d = util.join(root, relId)
    fs.mkdirs(d)
    for name, content in pairs(files) do
        local p = util.join(d, name)
        fs.mkdirs(util.dirname(p))
        fs.write(p, content)
    end
    return d
end

-------------------------------------------------------------------------------
-- 1. AC-020: `version.lua` strict weak ordering (transitivity!), schemes, ops
-------------------------------------------------------------------------------
do
    local sample = {
        "0.0.3", "0.0.4", "0.2.3", "0.2.9", "0.3.0",
        "1.1.1-rc1", "1.1.1", "1.1.1.0", "1.1.1w", "1.1.1.1", "1.1.2",
        "2.0.0-alpha", "2.0.0-rc1", "2.0.0", "75-2", "76-1",
        "20240116.2", "20240722.0", "vulkan-sdk-1.3.290.0", "vulkan-sdk-1.3.296.0",
    }
    local transOk = true
    local badTriple = nil
    for _, a in ipairs(sample) do
        for _, b in ipairs(sample) do
            local ab = version.compare(a, b)
            local ba = version.compare(b, a)
            if ab ~= -ba then
                transOk = false; badTriple = a .. " vs " .. b .. " antisym"
            end
            for _, c in ipairs(sample) do
                local bc = version.compare(b, c)
                local ac = version.compare(a, c)
                if ab <= 0 and bc <= 0 and ac > 0 then
                    transOk = false
                    badTriple = a .. "<=" .. b .. "<=" .. c .. " violated (ac=" .. ac .. ")"
                end
            end
        end
    end
    check("AC-020: strict weak ordering (antisymmetry + transitivity across all 8000 triples)", transOk, badTriple)
    check("AC-020: 1.1.1 == 1.1.1.0 < 1.1.1w < 1.1.1.1 < 1.1.2",
        version.compare("1.1.1", "1.1.1.0") == 0
        and version.compare("1.1.1.0", "1.1.1w") < 0
        and version.compare("1.1.1w", "1.1.1.1") < 0
        and version.compare("1.1.1.1", "1.1.2") < 0)
    check("AC-020: semver treats 1.2.3-1 as prerelease < 1.2.3", version.compare("1.2.3-1", "1.2.3", "semver") < 0)
    check("AC-020: natural treats 76-1 as numeric patch > 76", version.compare("76-1", "76", "natural") > 0)
    check("AC-020: unknown range operator '===1.0.0' fails closed (false)", version.satisfies("1.0.0", "===1.0.0") == false)
    check("AC-020: '!=1.0.0' rejects 1.0.0 and accepts 1.0.1", version.satisfies("1.0.0", "!=1.0.0") == false and version.satisfies("1.0.1", "!=1.0.0") == true)
    check("AC-020: select forwards scheme", version.select({ "1.2.3-1", "1.2.3" }, { "<1.2.3" }, nil, "semver") == "1.2.3-1")
    check("AC-020: ranges_compatible detects conflicting exact pins", version.ranges_compatible({ "=1.0.0", "=2.0.0" }) == false)
end

-------------------------------------------------------------------------------
-- 2. AC-021: `features.lua` Schema v2 strict validation + solver + negative tests
-------------------------------------------------------------------------------
do
    -- Missing schema rejected
    local noSchema = features.parse_doc({ port = "ports/noschema", version = "1.0.0" }, "mem")
    check("AC-021: missing schema rejected by validate()", #features.validate(noSchema) > 0)

    -- Invalid run_mode, stdin_mode, isolation, mode scope, provider_override scope, legacy requires rejected
    local badFields = features.parse_doc({
        schema = 2, port = "ports/bad", version = "1.0.0",
        run_mode = "daemon", stdin_mode = "raw",
        permissions = { isolation = "root_unconfined" },
        provider_overrides = { ["@http"] = { provider = "x", scope = "global_world" } },
        modes = { m1 = { scope = "kernel", requires = { "a" } } },
        features = { f1 = { dependencies = { "b" } } },
    }, "mem")
    local bfErrs = features.validate(badFields)
    check("AC-021: invalid run_mode/stdin_mode/isolation/scope/provider_overrides/legacy all caught", #bfErrs >= 7, "got " .. tostring(#bfErrs))

    -- Explicit unknown mode must throw E_FEATURE_UNSAT (no silent fallback!)
    local mDoc = features.parse_doc({
        schema = 2, port = "ports/m", version = "1.0.0",
        default_mode = "source",
        modes = { source = {} },
    }, "mem")
    local okBadM, errBadM = pcall(features.resolve, mDoc, { mode = "apt" })
    check("AC-021/AC-038: explicit unknown mode='apt' throws E_FEATURE_UNSAT", (not okBadM) and tostring(errBadM):find("E_FEATURE_UNSAT", 1, true) ~= nil, errBadM)

    -- Negative numeric comparison in eval_when_3val
    check("AC-021: negative numeric gte/lt in eval_when_3val",
        features.eval_when_3val({ temp = { gte = -10, lt = 0 } }, { temp = -5 }) == "true"
        and features.eval_when_3val({ temp = { gte = -10, lt = 0 } }, { temp = -20 }) == "false")

    -- Opaque domain passthrough preserved in doc.raw
    local opaqueDoc = features.parse_doc({
        schema = 2, port = "ports/opaque", version = "1.0.0",
        custom_domain_key = { a = 1, b = "hello" },
    }, "mem")
    check("AC-021: opaque domain keys preserved untouched in doc.raw", opaqueDoc.raw.custom_domain_key.b == "hello")
end

-------------------------------------------------------------------------------
-- 3. AC-023..028, AC-035, AC-051..058, AC-067, AC-069: Real Store + `port.install`
-------------------------------------------------------------------------------
do
    local stDir = util.join(BASE, "store1")
    local portsRoot = util.join(BASE, "ports_repo")
    local st = store.new(stDir)
    paths.allow_root(portsRoot)

    -- 3a. Multi-output port (`runtime` + `development` with `consume_outputs: ["runtime"]`, AC-024/AC-025/AC-054)
    write_port(portsRoot, "ports/multi", {
        ["features.yaml"] = [[
schema: 2
lua_api: "1.0"
port: ports/multi
version: "1.0.0"
description: "Multi-output test port"
outputs:
  development:
    consume_outputs: ["runtime"]
  runtime: {}
default_mode: source
modes:
  source: {}
]],
        ["build.lua"] = [[
return {
    build = function(ctx)
        local rtPfx = ctx.output_prefix("runtime")
        local devPfx = ctx.output_prefix("development")
        ctx.fs.mkdirs(rtPfx .. "/lib")
        ctx.fs.write(rtPfx .. "/lib/libmulti.so", "MULTI_RT_ELF")
        ctx.fs.mkdirs(devPfx .. "/include")
        ctx.fs.write(devPfx .. "/include/multi.h", "#define MULTI 1\n")
    end,
}
]],
        ["use.lua"] = [[
return {
    consume = function(ctx, env, dm)
        ctx.env_set("MULTI_INCLUDE", dm.prefix .. "/include", "set")
    end,
    activate = function(ctx, env, dm)
        ctx.env_set("MULTI_ACTIVE", dm.prefix, "set")
    end,
}
]],
    })

    local multiPlanOpts = {
        ports = { portsRoot },
        host_profile_id = "linux-x86_64",
        target_profile_id = "linux-x86_64",
        host_facts = { os = "linux", arch = "x86_64" },
        target_facts = { os = "linux", arch = "x86_64" },
    }
    local multiInstalled = port.install(st, { features.parse_dep_spec("ports/multi:development") }, multiPlanOpts)
    local allM = store.all_manifests(st)
    local rtM, devM
    for _, m in pairs(allM) do
        if m.name == "ports/multi" and m.output_name == "runtime" then rtM = m end
        if m.name == "ports/multi" and m.output_name == "development" then devM = m end
    end
    check("AC-024/AC-025: multi-output commits BOTH runtime & development sharing DerivationKey with distinct OutputKeys",
        rtM ~= nil and devM ~= nil and rtM.derivation_key == devM.derivation_key and rtM.key ~= devM.key)
    check("AC-025/AC-054: development manifest records sibling runtime OutputKey in consume_deps (no cycle)",
        devM ~= nil and util.contains(devM.consume_deps or {}, rtM.key) and (devM.sibling_outputs and devM.sibling_outputs.runtime == rtM.key))

    -- 3b. AC-056: Provenance recorded on real build, NOT forged on cache-hit reuse!
    local provBefore = #store.read_provenance(st, rtM.derivation_key)
    local manBefore = fs.read(util.join(st.manifest, devM.key .. ".json"))
    port.install(st, { features.parse_dep_spec("ports/multi:development") }, multiPlanOpts)
    local provAfter = #store.read_provenance(st, rtM.derivation_key)
    local manAfter = fs.read(util.join(st.manifest, devM.key .. ".json"))
    check("AC-056: provenance recorded on initial build and NOT duplicated on cache hit", provBefore == 1 and provAfter == 1, "before=" .. provBefore .. " after=" .. provAfter)
    check("AC-056: committed manifest is immutable across cache-hit reuse", manBefore == manAfter)

    -- 3c. AC-035: `--frozen` 3-tier lock rejects tampered derivation_key and content_digest!
    local okFrozDeriv, errFrozDeriv = pcall(port.install, st, { features.parse_dep_spec("ports/multi:development") }, util.merge(multiPlanOpts, {
        frozen = true,
        lock_entries = { ["ports/multi"] = { derivation_key = "0000_TAMPERED_DERIV" } },
    }))
    check("AC-035: --frozen rejects tampered derivation_key with E_RECIPE_SOURCE_DRIFT",
        (not okFrozDeriv) and tostring(errFrozDeriv):find("E_RECIPE_SOURCE_DRIFT", 1, true) ~= nil, errFrozDeriv)

    local okFrozContent, errFrozContent = pcall(port.install, st, { features.parse_dep_spec("ports/multi:development") }, util.merge(multiPlanOpts, {
        frozen = true,
        lock_entries = { ["ports/multi"] = { derivation_key = devM.derivation_key, content_digest = "0000_TAMPERED_CONTENT" } },
    }))
    check("AC-035: --frozen rejects tampered content_digest with E_ARTIFACT_CONTENT_CONFLICT",
        (not okFrozContent) and tostring(errFrozContent):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil, errFrozContent)

    -- 3d. AC-026: Staging path leak gate (`E_STAGING_PATH_LEAK`) rejects leaky `.pc` & leaves 0 manifests!
    write_port(portsRoot, "ports/leaky", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/leaky\nversion: \"1.0.0\"\ndefault_mode: source\nmodes:\n  source: {}\n",
        ["build.lua"] = [[
return {
    build = function(ctx)
        ctx.fs.mkdirs(ctx.prefix .. "/lib/pkgconfig")
        ctx.fs.write(ctx.prefix .. "/lib/pkgconfig/leaky.pc", "prefix=" .. ctx.staging_prefix .. "\nName: leaky\n")
    end,
}
]],
        ["use.lua"] = "return { consume = function() end }\n",
    })
    local okLeak, errLeak = pcall(port.install, st, { features.parse_dep_spec("ports/leaky") }, multiPlanOpts)
    check("AC-026: staging path leak in .pc fails with E_STAGING_PATH_LEAK",
        (not okLeak) and tostring(errLeak):find("E_STAGING_PATH_LEAK", 1, true) ~= nil, errLeak)
    check("AC-026/AC-054: failed leaky build commits ZERO manifest", port.find_installed(st, "ports/leaky") == nil)

    -- 3e. AC-027: ObservedABI satisfies DeclaredABI hard gate (`E_ABI_INCOMPATIBLE`)!
    write_port(portsRoot, "plugins/test-abi-axis", {
        ["features.yaml"] = [[
schema: 2
lua_api: "1.0"
port: plugins/test-abi-axis
version: "1.0.0"
plugin:
  entry: "plugin.lua"
default_mode: source
modes:
  source: {}
]],
        ["build.lua"] = [[
return {
    build = function(ctx)
        ctx.install_plugin_files({ "plugin.lua" })
        return { plugin_entry = "plugin.lua" }
    end,
}
]],
        ["plugin.lua"] = [[
return {
    init = function(scope)
        local fs = scope:fs()
        return {
            api = { name = "test-abi-axis" },
            abi_axes = {
                {
                    name = "demo_axis",
                    priority = 10,
                    identity_part = function(facts) return facts.demo_abi or "v1" end,
                    inspect_artifact = function(_, stageDir)
                        local tag = fs.read(stageDir .. "/share/demo_abi.txt")
                        return { identity_part = tag and tag:gsub("%s+$", "") or "v1" }
                    end,
                },
            },
        }
    end,
}
]],
    })
    write_port(portsRoot, "ports/abi-bad", {
        ["features.yaml"] = [[
schema: 2
lua_api: "1.0"
port: ports/abi-bad
version: "1.0.0"
default_mode: source
modes:
  source:
    build_dependencies:
      - "plugins/test-abi-axis"
]],
        ["build.lua"] = [[
return {
    build = function(ctx)
        ctx.fs.mkdirs(ctx.prefix .. "/share")
        -- Intentionally emit v2 when declared ABI is v1!
        ctx.fs.write(ctx.prefix .. "/share/demo_abi.txt", "v2_MISMATCH\n")
    end,
}
]],
        ["use.lua"] = "return { consume = function() end }\n",
    })
    local okAbiBad, errAbiBad = pcall(port.install, st, { features.parse_dep_spec("ports/abi-bad") }, multiPlanOpts)
    check("AC-027: ObservedABI mismatch FAILS HARD with E_ABI_INCOMPATIBLE",
        (not okAbiBad) and tostring(errAbiBad):find("E_ABI_INCOMPATIBLE", 1, true) ~= nil, errAbiBad)
    check("AC-027: ABI-violating artifact leaves ZERO committed manifest", port.find_installed(st, "ports/abi-bad") == nil)

    -- 3f. AC-052: `E_ENV_CONFLICT` when two deps `set` conflicting env vars in `use.lua`
    write_port(portsRoot, "ports/env-a", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/env-a\nversion: \"1.0.0\"\ndefault_mode: source\nmodes:\n  source: {}\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/a', 'a') end }\n",
        ["use.lua"] = "return { consume = function(ctx) ctx.env_set('CONFLICT_VAR', 'VAL_A', 'set') end }\n",
    })
    write_port(portsRoot, "ports/env-b", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/env-b\nversion: \"1.0.0\"\ndefault_mode: source\nmodes:\n  source: {}\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/b', 'b') end }\n",
        ["use.lua"] = "return { consume = function(ctx) ctx.env_set('CONFLICT_VAR', 'VAL_B', 'set') end }\n",
    })
    write_port(portsRoot, "ports/env-consumer", {
        ["features.yaml"] = [[
schema: 2
lua_api: "1.0"
port: ports/env-consumer
version: "1.0.0"
default_mode: source
modes:
  source:
    consume_dependencies:
      - "ports/env-a"
      - "ports/env-b"
]],
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/c', 'c') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    local okEnvC, errEnvC = pcall(port.install, st, { features.parse_dep_spec("ports/env-consumer") }, multiPlanOpts)
    check("AC-052: conflicting use.lua env_set('set') fails with E_ENV_CONFLICT",
        (not okEnvC) and tostring(errEnvC):find("E_ENV_CONFLICT", 1, true) ~= nil, errEnvC)

    -- 3g. AC-039..042: Multi-version coexistence + E_VERSION_UNSAT + E_DIAMOND_VERSION_CONFLICT
    write_port(portsRoot, "ports/libver", {
        ["features.yaml"] = [[
schema: 2
lua_api: "1.0"
port: ports/libver
version: "2.0.0"
versions:
  "1.0.0": {}
  "2.0.0": {}
exports_link_artifacts: true
default_mode: source
modes:
  source: {}
]],
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/lib'); ctx.fs.write(ctx.prefix .. '/lib/libv.a', ctx.version) end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    port.install(st, { features.parse_dep_spec("ports/libver@1.0.0") }, multiPlanOpts)
    port.install(st, { features.parse_dep_spec("ports/libver@2.0.0") }, multiPlanOpts)
    local libverAll = port.find_all_installed(st, "ports/libver")
    check("AC-039: multi-version coexistence (1.0.0 & 2.0.0 coexist in same Store)", #libverAll == 2)

    local idx = graph.build_index({ portsRoot }, { store = st })
    local okUnsat, errUnsat = pcall(graph.plan, idx, { features.parse_dep_spec("ports/libver@>=9.0.0") }, multiPlanOpts)
    check("AC-042: impossible version constraint raises E_VERSION_UNSAT",
        (not okUnsat) and tostring(errUnsat):find("E_VERSION_UNSAT", 1, true) ~= nil, errUnsat)

    write_port(portsRoot, "ports/mid-a", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/mid-a\nversion: \"1.0.0\"\nexports_link_artifacts: true\ndefault_mode: source\nmodes:\n  source:\n    runtime_dependencies:\n      - \"ports/libver@=1.0.0\"\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/lib'); ctx.fs.write(ctx.prefix .. '/lib/a', 'a') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    write_port(portsRoot, "ports/mid-b", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/mid-b\nversion: \"1.0.0\"\nexports_link_artifacts: true\ndefault_mode: source\nmodes:\n  source:\n    runtime_dependencies:\n      - \"ports/libver@=2.0.0\"\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/lib'); ctx.fs.write(ctx.prefix .. '/lib/b', 'b') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    write_port(portsRoot, "ports/top-diamond", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/top-diamond\nversion: \"1.0.0\"\nexports_link_artifacts: true\ndefault_mode: source\nmodes:\n  source:\n    runtime_dependencies:\n      - \"ports/mid-a\"\n      - \"ports/mid-b\"\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/bin'); ctx.fs.write(ctx.prefix .. '/bin/t', 't') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    local idxD = graph.build_index({ portsRoot }, { store = st })
    local okDiam, errDiam = pcall(graph.plan, idxD, { features.parse_dep_spec("ports/top-diamond") }, multiPlanOpts)
    check("AC-042: single-link-closure diamond conflict raises E_DIAMOND_VERSION_CONFLICT or E_VERSION_UNSAT",
        (not okDiam) and (tostring(errDiam):find("E_DIAMOND_VERSION_CONFLICT", 1, true) ~= nil or tostring(errDiam):find("E_VERSION_UNSAT", 1, true) ~= nil), errDiam)

    -- 3h. AC-036/AC-037: 6-level @capability{traits} + provider_overrides (self vs bootstrap_subtree)
    write_port(portsRoot, "plugins/cap-p1", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: plugins/cap-p1\nversion: \"1.0.0\"\nprovides:\n  - \"@demo-cap{fast}\"\nplugin:\n  entry: plugin.lua\ndefault_mode: source\nmodes:\n  source: {}\n",
        ["build.lua"] = "return { build = function(ctx) ctx.install_plugin_files({'plugin.lua'}); return { plugin_entry = 'plugin.lua' } end }\n",
        ["plugin.lua"] = "return { init = function() return { api = { id = 'p1' } } end }\n",
    })
    write_port(portsRoot, "plugins/cap-p2", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: plugins/cap-p2\nversion: \"1.0.0\"\nprovides:\n  - \"@demo-cap{fast,secure}\"\nplugin:\n  entry: plugin.lua\ndefault_mode: source\nmodes:\n  source: {}\n",
        ["build.lua"] = "return { build = function(ctx) ctx.install_plugin_files({'plugin.lua'}); return { plugin_entry = 'plugin.lua' } end }\n",
        ["plugin.lua"] = "return { init = function() return { api = { id = 'p2' } } end }\n",
    })
    write_port(portsRoot, "ports/need-secure", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/need-secure\nversion: \"1.0.0\"\ndefault_mode: source\nmodes:\n  source:\n    build_dependencies:\n      - \"@demo-cap{fast,secure}\"\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/ok', 'ok') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    write_port(portsRoot, "ports/need-ambig", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/need-ambig\nversion: \"1.0.0\"\ndefault_mode: source\nmodes:\n  source:\n    build_dependencies:\n      - \"@demo-cap{fast}\"\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/ok', 'ok') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    write_port(portsRoot, "ports/need-override", {
        ["features.yaml"] = "schema: 2\nlua_api: \"1.0\"\nport: ports/need-override\nversion: \"1.0.0\"\nprovider_overrides:\n  \"@demo-cap\":\n    provider: plugins/cap-p1\n    scope: self\ndefault_mode: source\nmodes:\n  source:\n    build_dependencies:\n      - \"@demo-cap{fast}\"\n",
        ["build.lua"] = "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/ok', 'ok') end }\n",
        ["use.lua"] = "return { consume = function() end }\n",
    })
    local idxCap = graph.build_index({ portsRoot }, { store = st })
    local planSec = graph.plan(idxCap, { features.parse_dep_spec("ports/need-secure") }, multiPlanOpts)
    check("AC-037: parameterized @demo-cap{fast,secure} uniquely selects plugins/cap-p2",
        planSec.order[1].port_id == "plugins/cap-p2")
    local okAmb, errAmb = pcall(graph.plan, idxCap, { features.parse_dep_spec("ports/need-ambig") }, multiPlanOpts)
    check("AC-037: ambiguous @demo-cap{fast} with 2 providers fails with multiple matching providers",
        (not okAmb) and tostring(errAmb):find("E_CAPABILITY_UNRESOLVED", 1, true) ~= nil and tostring(errAmb):find("multiple matching providers", 1, true) ~= nil, errAmb)
    local planOv = graph.plan(idxCap, { features.parse_dep_spec("ports/need-override") }, multiPlanOpts)
    check("AC-036: provider_overrides[self] resolves ambiguity to plugins/cap-p1",
        planOv.order[1].port_id == "plugins/cap-p1")

    -- 3i. AC-030: `graph.project()` excludes non-portable system artifact from deploy closure & reports it
    local nonPortGraph = {
        app = { runtime_deps = { "syslib" }, consume_deps = {}, build_deps = {}, portable = true },
        syslib = { runtime_deps = {}, consume_deps = {}, build_deps = {}, portable = false, scope = "system" },
    }
    local deployNP = graph.project(nonPortGraph, { "app" }, { purpose = "deploy" })
    check("AC-030: graph.project(deploy) excludes non-portable system artifact and records skipped_non_portable",
        deployNP.keys["app"] == true and deployNP.keys["syslib"] == nil and util.contains(deployNP.skipped_non_portable or {}, "syslib"))

    -- 3j. AC-067: Delete `installed-plugins.json` and rebuild losslessly from `manifest/*.json`
    local npStage = util.join(st.pkg, ".stage-natplug")
    fs.mkdirs(util.join(npStage, "lib"))
    fs.write(util.join(npStage, "lib", "demo.so"), "FAKE_ELF_PAYLOAD")
    store.commit_staged(st, "natplug-1.0-cccc111122223333", npStage, {
        name = "plugins/natplug", version = "1.0.0", scope = "store", portable = true,
        derivation_key = "d-natplug", output_digest = "cccc1111222233334444555566667777",
        native_plugin = {
            rel_path = "lib/demo.so",
            symbol = "gcpkg_plugin_entry",
            abi_mode = "gcpkg_rpc_v1",
            abi_major = 1, abi_minor = 0,
            struct_size = 64, rpc_struct_size = 64,
            isolation = "subprocess",
            sha256 = util.sha256("FAKE_ELF_PAYLOAD"),
        },
    })
    local idxFile = util.join(st.state, "installed-plugins.json")
    store.sync_plugin_index(st)
    local beforeText = fs.read(idxFile)
    check("AC-067: installed-plugins.json generated for native_plugin manifest",
        fs.isfile(idxFile) and type(beforeText) == "string" and beforeText:find("natplug-1.0-cccc111122223333", 1, true) ~= nil)
    fs.rm(idxFile)
    check("AC-067: installed-plugins.json deleted", not fs.isfile(idxFile))
    store.sync_plugin_index(st)
    local afterText = fs.read(idxFile)
    check("AC-067: installed-plugins.json rebuilt losslessly from manifest/*.json",
        fs.isfile(idxFile) and beforeText == afterText)
    store.clean_slot_artifacts(st, "natplug-1.0-cccc111122223333", store.all_manifests(st)["natplug-1.0-cccc111122223333"], {})

    -- 3k. AC-046/AC-047/AC-069: FOREIGN_HOST vs BROKEN vs E_SYSTEM_PACKAGE_DRIFT (`liveness_paths`)
    local liveFile = util.join(BASE, "fake_host_tool")
    fs.write(liveFile, "HOST_TOOL_V1")
    local sysStage = util.join(st.pkg, ".stage-sys-live")
    fs.mkdirs(util.join(sysStage, "bin"))
    fs.write(util.join(sysStage, "bin", "wrapper"), "#!/bin/sh\n")
    store.commit_staged(st, "syslive-1.0-1111222233334444", sysStage, {
        name = "ports/syslive", version = "1.0", scope = "system", portable = false,
        host_id = store.host_id(),
        derivation_key = "d-syslive", output_digest = "11112222333344445555666677778888",
        liveness_paths = { liveFile },
    })
    local vOk = port.verify(st, { runtime = true })
    check("AC-069: verify passes when liveness_paths exist on current host", vOk.ok == true, table.concat(vOk.errors or {}, "; "))
    fs.rm(liveFile)
    local vDrift = port.verify(st, { runtime = true })
    check("AC-069: verify detects missing liveness_paths with E_SYSTEM_PACKAGE_DRIFT",
        vDrift.ok == false and table.concat(vDrift.errors or {}, ";"):find("E_SYSTEM_PACKAGE_DRIFT", 1, true) ~= nil,
        table.concat(vDrift.errors or {}, "; "))
    -- Clean up drifted manifest and insert a FOREIGN_HOST manifest
    store.clean_slot_artifacts(st, "syslive-1.0-1111222233334444", store.all_manifests(st)["syslive-1.0-1111222233334444"], {})
    local forStage = util.join(st.pkg, ".stage-foreign")
    fs.mkdirs(util.join(forStage, "bin"))
    fs.write(util.join(forStage, "bin", "w"), "#!/bin/sh\n")
    store.commit_staged(st, "foreign-1.0-aaaa222233334444", forStage, {
        name = "ports/foreign", version = "1.0", scope = "system", portable = false,
        host_id = "DIFFERENT_HOST_XYZ_9999",
        derivation_key = "d-foreign", output_digest = "aaaa2222333344445555666677778888",
        liveness_paths = { "/nonexistent/on/this/host" },
    })
    local vFor = port.verify(st, { runtime = true })
    check("AC-046: FOREIGN_HOST manifest is NOT treated as BROKEN error on another host", vFor.ok == true, table.concat(vFor.errors or {}, "; "))
end

-------------------------------------------------------------------------------
-- 4. AC-060..AC-065: Boundary #79 Channel Helpers (Cross-Store Ledger, Entity Continuity, Bare Dir Guard)
-------------------------------------------------------------------------------
do
    local extChunk = gcpkg.sys.loadchunk_env(repoRoot .. "/plugins/channels/external/plugin.lua", _ENV)
    local extMod = extChunk.init({ fs = function() return fs end }, {})
    local ext = extMod.api

    local homeDir = util.join(BASE, "fake_gcpkg_home")
    local stA = util.join(BASE, "cross_store_A")
    local stB = util.join(BASE, "cross_store_B")
    fs.mkdirs(util.join(stA, "manifest"))
    fs.mkdirs(util.join(stB, "manifest"))

    -- Host-level serial lock under `$GCPKG_HOME/locks/`
    local lockRan = false
    ext.with_host_lock({ home = homeDir }, "apt", function() lockRan = true end)
    check("AC-060: with_host_lock creates host-level lock under $GCPKG_HOME/locks/",
        lockRan and fs.isfile(util.join(homeDir, "locks", "host-channel-apt.lock")))

    -- Record Store A & Store B refs in `$GCPKG_HOME/host-pkg-refs.json`
    ext.record_host_refs({ home = homeDir, store_root = stA }, "plugins/channels/apt", { "libdemo-dev" })
    ext.record_host_refs({ home = homeDir, store_root = stB }, "plugins/channels/apt", { "libdemo-dev" })
    fs.write(util.join(stB, "manifest", "demo-b.json"), json.encode({
        key = "demo-b",
        host_provenance = { channel = "plugins/channels/apt", installed_packages = { "libdemo-dev" } },
    }))
    local blk1, rsn1 = ext.check_cross_store_refs({ home = homeDir, store_root = stA }, "plugins/channels/apt", "libdemo-dev")
    check("AC-063: cross-Store ledger blocks purge when Store B still references libdemo-dev", blk1 == true, rsn1)

    -- Remove Store B's manifest -> Store A is now unblocked!
    fs.rm(util.join(stB, "manifest", "demo-b.json"))
    local blk2, rsn2 = ext.check_cross_store_refs({ home = homeDir, store_root = stA }, "plugins/channels/apt", "libdemo-dev")
    check("AC-063: cross-Store ledger allows purge once Store B no longer references libdemo-dev", blk2 == false, rsn2)

    -- Make Store B directory inaccessible (deleted/unmounted) -> CONSERVATIVE KEEP!
    fs.rm(stB)
    local blk3, rsn3 = ext.check_cross_store_refs({ home = homeDir, store_root = stA }, "plugins/channels/apt", "libdemo-dev")
    check("AC-063: cross-Store ledger CONSERVATIVELY KEEPS when Store B is inaccessible!",
        blk3 == true and tostring(rsn3):find("inaccessible", 1, true) ~= nil, rsn3)

    -- Entity continuity check (AC-064)
    local contSame = ext.check_entity_continuity("libdemo-dev", "1.2.3-1", { installed_versions = { ["libdemo-dev"] = "1.2.3-1" } })
    local contDrift, driftRsn = ext.check_entity_continuity("libdemo-dev", "1.2.4-1", { installed_versions = { ["libdemo-dev"] = "1.2.3-1" } })
    check("AC-064: entity continuity passes on matching version and invalidates ownership on external upgrade",
        contSame == true and contDrift == false, driftRsn)

    -- Bare system dir guard
    check("AC-060/Boundary #43: is_bare_system_dir catches /usr, /usr/include, /usr/lib, multiarch, homebrew",
        ext.is_bare_system_dir("/usr") and ext.is_bare_system_dir("/usr/include")
        and ext.is_bare_system_dir("/usr/lib/x86_64-linux-gnu") and ext.is_bare_system_dir("/opt/homebrew/lib")
        and not ext.is_bare_system_dir("/opt/custom-sdk/include"))
end

-------------------------------------------------------------------------------
-- 5. AC-099: `sandboxed_strict` TrustedMechanismProvider enforcement in `plugins.lua`
-------------------------------------------------------------------------------
do
    local fakeScope = {
        store = nil,
        all_manifests = {
            ["sb-key"] = { key = "sb-key", name = "plugins/sandbox/untrusted", prefix = BASE, runtime_deps = {} },
        },
        abi_axes = function() return {} end,
        path_env = function() return "" end,
        deps = function() return {} end,
        select_service = function(_, cat)
            if cat == "os_sandbox" then
                return { wrap = function(c) return c end }, { owner_key = "sb-key" }
            end
            return nil
        end,
    }
    local fakeBin = util.join(BASE, "fake_plugin.so")
    fs.write(fakeBin, "FAKE_SO")
    local rt = plugins.runtime()
    local badMan = {
        key = "p-strict",
        name = "ports/strict-plug",
        prefix = BASE,
        permissions = { isolation = "sandboxed_strict" },
        native_plugin = {
            rel_path = "fake_plugin.so",
            symbol = "gcpkg_plugin_entry",
            abi_mode = "gcpkg_rpc_v1",
            abi_major = rt.abi_major,
            abi_minor = rt.abi_minor,
            struct_size = rt.struct_size,
            rpc_struct_size = rt.rpc_struct_size,
            isolation = "sandboxed_strict",
        },
    }
    local okStrict, errStrict = pcall(plugins.load_from_manifest, fakeScope, badMan)
    check("AC-099: plugins.load_from_manifest under sandboxed_strict REJECTS unanchored os_sandbox with E_SANDBOX_UNAVAILABLE",
        (not okStrict) and tostring(errStrict):find("E_SANDBOX_UNAVAILABLE", 1, true) ~= nil, errStrict)
end

-- Cleanup temp test dir
fs.rm(BASE)

print(string.format("test_ac020_to_069_core: %d passed, %d failed", pass, fail))
if fail > 0 then error("test_ac020_to_069_core failed (" .. tostring(fail) .. " failures): " .. table.concat(failMsgs, " | ")) end
