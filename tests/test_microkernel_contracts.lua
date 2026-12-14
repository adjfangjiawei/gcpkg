-- tests/test_microkernel_contracts.lua
-- Executable contract tests for Cycle 2 microkernel invariants (AC-002 ~ AC-022, AC-099):
--   1. Sealed `_ENV` sandbox isolation & `require("gcpkg.features")` pure exports
--   2. `features.lua` schema:2 validation (`E_LUA_API_INCOMPATIBLE`, legacy rejection, multi-node sibling output cycle DFS, 3-valued `eval_when_3val`)
--   3. `version.lua` natural & semver boundary cases
--   4. `sandbox.lua` permission lattice monotonicity, isolation/resource bounds, `verify_trusted_mechanism` explicit anchor & nil-digest rejection, secret redaction
--   5. `bus.lua` `VisibilityClosure ⊆ InstallationClosure` isolation & map-keyed `ImmutableOutputRef` anti-conflict check
--   6. `util.canonical_encode_v1` exact wire encoding matching all 5 frozen §9.4 test vectors

local scriptPath = debug.getinfo(1, "S").source:sub(2)
local repoRoot = scriptPath:match("^(.*)/tests/[^/]+$") or "."
package.path = repoRoot .. "/lua/?.lua;" .. repoRoot .. "/lua/?/init.lua;" .. package.path

local pass, fail = 0, 0
local function check(name, cond, detail)
    if cond then
        pass = pass + 1
    else
        fail = fail + 1
        io.stderr:write("FAIL: " .. name .. (detail and (" :: " .. tostring(detail)) or "") .. "\n")
    end
end

-- Provide a minimal mock `gcpkg.sys` when invoked under standalone `lua5.4` (no C++ binary).
local function mk_tmp_dir(tag)
    local p = "/tmp/gcpkg_mk_test_" .. tag .. "_" .. tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
    os.execute("mkdir -p '" .. p .. "'")
    return p
end

if not _G.gcpkg then
    local lfs_ok = false
    local function sh_ok(cmd)
        local ok, _, code = os.execute(cmd)
        return ok == true or code == 0
    end
    local NULL_SENTINEL = setmetatable({}, { __tostring = function() return "null" end })
    local ARRAY_MT = { __gcpkg_array = true }
    local function pure_canonical_encode_v1(v)
        if v == nil or v == NULL_SENTINEL then return "N;" end
        local tv = type(v)
        if tv == "boolean" then return v and "B1;" or "B0;" end
        if tv == "number" then
            if math.type and math.type(v) == "integer" then
                return "I" .. string.format("%d", v) .. ";"
            end
            if v ~= v or v == math.huge or v == -math.huge then error("NaN/Inf forbidden") end
            if v == 0.0 then v = 0.0 end
            local packed = string.pack(">d", v)
            local hex = packed:gsub(".", function(c) return string.format("%02x", string.byte(c)) end)
            return "F" .. hex .. ";"
        end
        if tv == "string" then
            return "S" .. tostring(#v) .. ":" .. v .. ";"
        end
        if tv == "table" then
            local mt = getmetatable(v)
            local isArr = (mt == ARRAY_MT)
            if not isArr then
                local n = 0
                local maxI = 0
                local allInt = true
                for k, _ in pairs(v) do
                    if type(k) == "number" and math.type(k) == "integer" and k >= 1 then
                        n = n + 1
                        if k > maxI then maxI = k end
                    else
                        allInt = false; break
                    end
                end
                isArr = allInt and n > 0 and n == maxI
            end
            if isArr then
                local parts = {}
                local len = #v
                for i = 1, len do parts[#parts + 1] = pure_canonical_encode_v1(v[i]) end
                return "A" .. tostring(len) .. "[" .. table.concat(parts) .. "]"
            else
                local ks = {}
                for k, _ in pairs(v) do ks[#ks + 1] = tostring(k) end
                table.sort(ks)
                local parts = {}
                for _, k in ipairs(ks) do
                    parts[#parts + 1] = pure_canonical_encode_v1(k) .. pure_canonical_encode_v1(v[k])
                end
                return "M" .. tostring(#ks) .. "{" .. table.concat(parts) .. "}"
            end
        end
        error("unsupported type: " .. tv)
    end
    local function sha256_str_fn(s)
        local tmp = "/tmp/gcpkg_sha_" .. tostring(math.random(100000, 999999))
        local f = assert(io.open(tmp, "wb")); f:write(s); f:close()
        local h = assert(io.popen("sha256sum '" .. tmp .. "'"))
        local line = h:read("*l") or ""
        h:close()
        os.remove(tmp)
        return line:match("^([0-9a-f]+)")
    end
    _G.gcpkg = {
        sys = {
            null = NULL_SENTINEL,
            empty_array = function(t) return setmetatable(t or {}, ARRAY_MT) end,
            canonical_encode_v1 = pure_canonical_encode_v1,
            canonical_hash_v1 = function(domain, val)
                return sha256_str_fn(pure_canonical_encode_v1(tostring(domain)) .. pure_canonical_encode_v1(val))
            end,
            os = function() return "linux" end,
            arch = function() return "x86_64" end,
            host_id = function() return "test-host-id" end,
            exists = function(p) return sh_ok("test -e '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            isfile = function(p) return sh_ok("test -f '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            isdir = function(p) return sh_ok("test -d '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            islink = function(p) return sh_ok("test -L '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            mkdirs = function(p) return sh_ok("mkdir -p '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            rm = function(p) return sh_ok("rm -rf '" .. tostring(p):gsub("'", "'\\''") .. "'") end,
            readfile = function(p)
                local f = io.open(p, "rb")
                if not f then return nil end
                local s = f:read("*a"); f:close(); return s
            end,
            writefile = function(p, s)
                local f = assert(io.open(p, "wb"))
                f:write(tostring(s or "")); f:close(); return true
            end,
            listdir = function(p)
                local out = {}
                local h = io.popen("ls -A '" .. tostring(p):gsub("'", "'\\''") .. "' 2>/dev/null")
                if h then
                    for line in h:lines() do out[#out + 1] = line end
                    h:close()
                end
                return out
            end,
            getenv = function(k) return os.getenv(k) end,
            realpath = function(p) return p end,
            loadchunk_env = function(path, env)
                local fn, err = loadfile(path, "t", env)
                if not fn then error(err, 0) end
                return fn()
            end,
            sha256_str = function(s)
                local tmp = "/tmp/gcpkg_sha_" .. tostring(math.random(100000, 999999))
                local f = assert(io.open(tmp, "wb")); f:write(s); f:close()
                local h = assert(io.popen("sha256sum '" .. tmp .. "'"))
                local line = h:read("*l") or ""
                h:close()
                os.remove(tmp)
                return line:match("^([0-9a-f]+)")
            end,
        },
        log = {
            info = function() end,
            warn = function() end,
            err = function() end,
            debug = function() end,
        },
    }
end

local util = require("gcpkg.util")
local version = require("gcpkg.version")
local features = require("gcpkg.features")
local sandbox = require("gcpkg.sandbox")
local bus = require("gcpkg.bus")

-------------------------------------------------------------------------------
-- 1. Sealed `_ENV` isolation & safe `require("gcpkg.features")` exports
-------------------------------------------------------------------------------
local tmpDir = mk_tmp_dir("sandbox")
local portScript = tmpDir .. "/probe.lua"
do
    local f = assert(io.open(portScript, "wb"))
    f:write([[
local feat = require("gcpkg.features")
return {
    has_sys = (gcpkg and gcpkg.sys ~= nil),
    has_io = (io ~= nil),
    has_dofile = (dofile ~= nil),
    has_loadfile = (loadfile ~= nil),
    has_debug = (debug ~= nil),
    has_os_exec = (os and os.execute ~= nil),
    has_os_getenv = (os and os.getenv ~= nil),
    env_denied = (not pcall(function() return os.getenv("PATH") end)),
    feat_eval_when = (type(feat.eval_when) == "function"),
    feat_eval_when_3val = (type(feat.eval_when_3val) == "function"),
    feat_parse_cap = (type(feat.parse_capability) == "function"),
    feat_parse_dep = (type(feat.parse_dep_spec) == "function"),
    feat_no_fs_load = (feat.load == nil),
    feat_no_nil_legacy = (feat.parse_dep_entry == nil and feat.match_when == nil),
}
]])
    f:close()
end

local res = sandbox.load_file(portScript, { port_dir = tmpDir, permissions = {} })
check("sealed _ENV hides gcpkg.sys", res.has_sys == false)
check("sealed _ENV hides io", res.has_io == false)
check("sealed _ENV hides dofile", res.has_dofile == false)
check("sealed _ENV hides loadfile", res.has_loadfile == false)
check("sealed _ENV hides debug", res.has_debug == false)
check("sealed _ENV hides os.execute", res.has_os_exec == false)
check("sealed _ENV denies os.getenv(PATH) without env_read", res.env_denied == true)
check("safe features exposes eval_when", res.feat_eval_when == true)
check("safe features exposes eval_when_3val", res.feat_eval_when_3val == true)
check("safe features exposes parse_capability", res.feat_parse_cap == true)
check("safe features exposes parse_dep_spec", res.feat_parse_dep == true)
check("safe features does NOT expose fs-reading load()", res.feat_no_fs_load == true)
check("safe features has no dead legacy keys", res.feat_no_nil_legacy == true)

-- Test env_read whitelist
local envScript = tmpDir .. "/env_probe.lua"
do
    local f = assert(io.open(envScript, "wb"))
    f:write([[local okP, errP = pcall(function() return os.getenv("PATH") end); return { okP = okP, errP = tostring(errP), h = os.getenv("HOME") }]])
    f:close()
end
local envRes = sandbox.load_file(envScript, { port_dir = tmpDir, permissions = { env_read = { "HOME" } } })
check("env_read whitelist allows HOME", envRes.h ~= nil)
check("env_read whitelist still blocks PATH with E_SANDBOX_VIOLATION", envRes.okP == false and envRes.errP:find("E_SANDBOX_VIOLATION", 1, true) ~= nil)

-------------------------------------------------------------------------------
-- 2. `features.lua` schema:2 validation + 3-valued eval + sibling cycle DFS
-------------------------------------------------------------------------------
check("eval_when_3val true", features.eval_when_3val({ os = "linux" }, { os = "linux" }) == "true")
check("eval_when_3val false", features.eval_when_3val({ os = "linux" }, { os = "windows" }) == "false")
check("eval_when_3val unknown", features.eval_when_3val({ libc = "glibc" }, { os = "linux" }) == "unknown")
check("eval_when_3val any short-circuits true", features.eval_when_3val({ any = { { os = "linux" }, { libc = "glibc" } } }, { os = "linux" }) == "true")
check("eval_when_3val any stays unknown", features.eval_when_3val({ any = { { os = "windows" }, { libc = "glibc" } } }, { os = "linux" }) == "unknown")

local okDoc = features.parse_doc({
    schema = 2,
    lua_api = "1.0",
    port = "ports/demo",
    version = "1.0.0",
    outputs = {
        runtime = {},
        development = { consume_outputs = { "runtime" } },
    },
}, "demo")
check("valid schema:2 lua_api 1.0 + acyclic outputs passes validate", #features.validate(okDoc) == 0)

local badApiDoc = features.parse_doc({
    schema = 2,
    lua_api = "2.0",
    port = "ports/demo",
    version = "1.0.0",
}, "demo")
local apiErrs = features.validate(badApiDoc)
check("lua_api 2.0 rejected with E_LUA_API_INCOMPATIBLE", #apiErrs > 0 and table.concat(apiErrs, ";"):find("E_LUA_API_INCOMPATIBLE", 1, true) ~= nil)

local cycOutDoc = features.parse_doc({
    schema = 2,
    port = "ports/demo",
    version = "1.0.0",
    outputs = {
        a = { consume_outputs = { "b" } },
        b = { consume_outputs = { "c" } },
        c = { consume_outputs = { "a" } },
    },
}, "demo")
local cycErrs = features.validate(cycOutDoc)
check("3-node sibling consume_outputs cycle rejected", #cycErrs > 0 and table.concat(cycErrs, ";"):find("E_DEPENDENCY_CYCLE", 1, true) ~= nil)

local legacyDoc = features.parse_doc({
    schema = 2,
    port = "ports/demo",
    version = "1.0.0",
    dependencies = { "ports/zlib--madler" },
}, "demo")
check("legacy dependencies: shorthand rejected", #features.validate(legacyDoc) > 0)

local featDoc = features.parse_doc({
    schema = 2,
    port = "ports/demo",
    version = "1.0.0",
    default_mode = "source",
    modes = { source = { features = { "tls" } } },
    features = {
        tls = { conflicts = { "notls" } },
        notls = {},
    },
}, "demo")
local okConflict, errConflict = pcall(function()
    features.resolve(featDoc, { mode = "source", features = { "tls", "notls" } })
end)
check("conflicting features raise E_FEATURE_UNSAT", (not okConflict) and tostring(errConflict):find("E_FEATURE_UNSAT", 1, true) ~= nil)

-------------------------------------------------------------------------------
-- 3. `version.lua` boundary cases
-------------------------------------------------------------------------------
check("natural: 1.1.1w > 1.1.1v", version.compare("1.1.1w", "1.1.1v") > 0)
check("natural: 76-1 > 75-2", version.compare("76-1", "75-2") > 0)
check("natural: vulkan-sdk-1.3.296.0 > vulkan-sdk-1.3.290.0", version.compare("vulkan-sdk-1.3.296.0", "vulkan-sdk-1.3.290.0") > 0)
check("natural: 20240722.0 > 20240116.2", version.compare("20240722.0", "20240116.2") > 0)
check("prerelease: 2.0.0-rc1 < 2.0.0", version.compare("2.0.0-rc1", "2.0.0") < 0)
check("caret ^0.2.3 satisfies 0.2.9", version.satisfies("0.2.9", "^0.2.3") == true)
check("caret ^0.2.3 rejects 0.3.0", version.satisfies("0.3.0", "^0.2.3") == false)
check("caret ^0.0.3 satisfies 0.0.3", version.satisfies("0.0.3", "^0.0.3") == true)
check("caret ^0.0.3 rejects 0.0.4", version.satisfies("0.0.4", "^0.0.3") == false)

-------------------------------------------------------------------------------
-- 4. `sandbox.lua` permission lattice + TrustedMechanismProvider + redaction
-------------------------------------------------------------------------------
local eff = sandbox.synthesize_permissions(
    { exec = true, net = true, isolation = "in_process", limits = { cpu_seconds = 600, memory_mb = 4096, max_fds = 1024, max_pids = 128 }, secrets = { "A", "B" } },
    { exec = true, net = false, min_isolation = "sandboxed", limits = { cpu_seconds = 120, max_fds = 256 }, secrets = { "B", "C" } },
    { net = true, isolation = "subprocess", limits = { memory_mb = 1024, max_pids = 64 } }
)
check("permission lattice: net = true ∩ false ∩ true = false", eff.net == false)
check("permission lattice: isolation = max(in_process, sandboxed, subprocess) = sandboxed", eff.isolation == "sandboxed")
check("permission lattice: cpu_seconds = min(600, 120) = 120", eff.limits.cpu_seconds == 120)
check("permission lattice: memory_mb = min(4096, 1024) = 1024", eff.limits.memory_mb == 1024)
check("permission lattice: max_fds = min(1024, 256) = 256", eff.limits.max_fds == 256)
check("permission lattice: max_pids = min(128, 64) = 64", eff.limits.max_pids == 64)
check("permission lattice: secrets = {A,B} ∩ {B,C} = {B}", #eff.secrets == 1 and eff.secrets[1] == "B")

local okWildR, errWildR = pcall(function()
    sandbox.synthesize_permissions({ fs_read = "*" }, {}, {}, { owner_id = "ports/untrusted" })
end)
check("permission lattice: non-channel fs_read='*' denied with E_PERMISSION_DENIED", (not okWildR) and tostring(errWildR):find("E_PERMISSION_DENIED", 1, true) ~= nil)
local okWildW, errWildW = pcall(function()
    sandbox.synthesize_permissions({ fs_write = "*" }, {}, {}, { owner_id = "plugins/channels/apt" })
end)
check("permission lattice: fs_write='*' denied with E_PERMISSION_DENIED", (not okWildW) and tostring(errWildW):find("E_PERMISSION_DENIED", 1, true) ~= nil)

-- TrustedMechanismProvider strict checks
local mechDir = mk_tmp_dir("mech")
local mechMan = { key = "mech-k1", name = "plugins/sandbox/bwrap", prefix = mechDir, runtime_deps = {} }
local okStrictEmpty, errStrictEmpty = sandbox.verify_trusted_mechanism(mechMan, "sandbox", {}, { ["mech-k1"] = mechMan }, { require_explicit_trust = true })
check("verify_trusted_mechanism rejects missing anchor under require_explicit_trust", not okStrictEmpty and errStrictEmpty:find("E_PERMISSION_DENIED", 1, true) ~= nil)

local okNilDigest, _ = sandbox.verify_trusted_mechanism(
    mechMan, -- content_digest is nil!
    "sandbox",
    { trusted_mechanism_providers = { sandbox = { { port = "plugins/sandbox/bwrap", content_digest = "sha256:expected" } } } },
    { ["mech-k1"] = mechMan }
)
check("verify_trusted_mechanism rejects nil content_digest when anchor specifies content_digest", not okNilDigest)

mechMan.content_digest = "sha256:expected"
local okGoodAnchor, errGoodAnchor = sandbox.verify_trusted_mechanism(
    mechMan,
    "sandbox",
    { trusted_mechanism_providers = { sandbox = { { port = "plugins/sandbox/bwrap", content_digest = "sha256:expected" } } } },
    { ["mech-k1"] = mechMan },
    { require_explicit_trust = true }
)
check("verify_trusted_mechanism accepts matching explicit anchor", okGoodAnchor == true, errGoodAnchor)

sandbox.register_secret_redaction("supersecret123")
check("secret redaction masks registered secret values", sandbox.redact_secrets("token=supersecret123 ok") == "token=*** ok")
check("secret redaction masks URI userinfo", sandbox.redact_secrets("https://user:pass@example.com/a") == "https://***@example.com/a")

-------------------------------------------------------------------------------
-- 5. `bus.lua` VisibilityClosure ⊆ InstallationClosure & ImmutableOutputRef
-------------------------------------------------------------------------------
local visRoot = mk_tmp_dir("vis")
local pA, pB, pC = visRoot .. "/A", visRoot .. "/B", visRoot .. "/C"
os.execute("mkdir -p '" .. pA .. "/bin' '" .. pB .. "/bin' '" .. pC .. "/bin'")
do
    local fB = assert(io.open(pB .. "/plugin.lua", "wb"))
    fB:write([[return { init = function() return { api = { tag = "B_PRIVATE" } } end }]])
    fB:close()
    local fC = assert(io.open(pC .. "/plugin.lua", "wb"))
    fC:write([[return { init = function() return { api = { tag = "C_PUBLIC" } } end }]])
    fC:close()
    local fA = assert(io.open(pA .. "/plugin.lua", "wb"))
    fA:write([[return { init = function(scope)
        local b = scope:use("plugins/private-b")
        local c = scope:use("plugins/public-c")
        return { api = { tag = "A_DIRECT", got_b = b.tag, got_c = c.tag } }
    end }]])
    fA:close()
end

local fakeManifests = {
    ["kB"] = { key = "kB", name = "plugins/private-b", prefix = pB, plugin_entry = "plugin.lua", runtime_deps = {}, content_digest = "shaB", manifest_digest = "manB" },
    ["kC"] = { key = "kC", name = "plugins/public-c", prefix = pC, plugin_entry = "plugin.lua", runtime_deps = {}, content_digest = "shaC", manifest_digest = "manC" },
    ["kA"] = {
        key = "kA",
        name = "plugins/direct-a",
        prefix = pA,
        plugin_entry = "plugin.lua",
        runtime_deps = { "kB", "kC" },
        public_runtime_deps = { "kC" },
        runtime_dep_refs = {
            ["kB"] = { output_key = "kB", expected_content_digest = "shaB", expected_manifest_digest = "manB" },
            ["kC"] = { output_key = "kC", expected_content_digest = "shaC", expected_manifest_digest = "manC" },
        },
        content_digest = "shaA",
        manifest_digest = "manA",
    },
}

local scopeP = bus.create_scope(nil, { "kA" }, { all_manifests = fakeManifests, build_dep_keys = { "kA" } })
local apiA = scopeP:use("plugins/direct-a")
check("VisibilityClosure: direct plugin A loads and uses its own private dep B", apiA.tag == "A_DIRECT" and apiA.got_b == "B_PRIVATE" and apiA.got_c == "C_PUBLIC")
check("VisibilityClosure: public re-export C IS visible to Port P", scopeP:has("plugins/public-c") and scopeP:use("plugins/public-c").tag == "C_PUBLIC")
check("VisibilityClosure: private transitive dep B is NOT visible to Port P (has=false)", scopeP:has("plugins/private-b") == false)
check("VisibilityClosure: dep('plugins/private-b') returns nil", scopeP:dep("plugins/private-b") == nil)
local okUseB, errUseB = pcall(function() scopeP:use("plugins/private-b") end)
check("VisibilityClosure: use('plugins/private-b') throws E_UNDECLARED_PLUGIN_DEPENDENCY", (not okUseB) and tostring(errUseB):find("E_UNDECLARED_PLUGIN_DEPENDENCY", 1, true) ~= nil)
check("VisibilityClosure: private dep B bin/ is NOT leaked into Port P PATH", scopeP:path_env():find(pB, 1, true) == nil)
check("VisibilityClosure: direct dep A bin/ IS in Port P PATH", scopeP:path_env():find(pA, 1, true) ~= nil)

-- Test map-keyed `runtime_dep_refs` tamper detection (`E_ARTIFACT_CONTENT_CONFLICT`)
fakeManifests["kB"].content_digest = "TAMPERED"
local okVerifyTamper, errVerifyTamper = bus.verify_runtime_closure(fakeManifests, "kA")
check("map-keyed ImmutableOutputRef detects content_digest tamper", (not okVerifyTamper) and tostring(errVerifyTamper):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil)
fakeManifests["kB"].content_digest = nil
local okVerifyNil, errVerifyNil = bus.verify_runtime_closure(fakeManifests, "kA")
check("map-keyed ImmutableOutputRef rejects nil content_digest bypass", (not okVerifyNil) and tostring(errVerifyNil):find("E_ARTIFACT_CONTENT_CONFLICT", 1, true) ~= nil)

-------------------------------------------------------------------------------
-- 6. §9.4 `canonical_encode_v1` 5 Frozen Test Vectors
-------------------------------------------------------------------------------
local vectors = {
    {
        name = "empty_obj",
        domain = "gcpkg.slot.v1",
        val = {},
        wire = "S13:gcpkg.slot.v1;M0{}",
        sha = "8d317b134ad3a77e6b3c5618b5fd3ba6f40edfe5fc59eccfc579b0ffda0b3b84",
    },
    {
        name = "empty_arr",
        domain = "gcpkg.slot.v1",
        val = util.empty_array(),
        wire = "S13:gcpkg.slot.v1;A0[]",
        sha = "4b393aeda5b3d9a7d03739f2dc2bfc3f15bacd8c6cd05ea78fb4a8a566a999e6",
    },
    {
        name = "scalar_distinction",
        domain = "gcpkg.slot.v1",
        val = { gcpkg.sys.null, false, 0, "0", "" },
        wire = "S13:gcpkg.slot.v1;A5[N;B0;I0;S1:0;S0:;]",
        sha = "76dc5b674c19a642fd845d7284b37ce4cbabd495f328c6b9c0dcd4ef64f7aa30",
    },
    {
        name = "sorted_map_ordered_args",
        domain = "gcpkg.slot.v1",
        val = { z = 1, a = { "-O2", "-D_FOO" } },
        wire = "S13:gcpkg.slot.v1;M2{S1:a;A2[S3:-O2;S6:-D_FOO;]S1:z;I1;}",
        sha = "a31e35a35cdef00f316ad62d0f0e7ac59ffe667ba9449abf87494b356a33ca64",
    },
    {
        name = "definition_v1",
        domain = "gcpkg.definition.v1",
        val = {
            schema = 2,
            id = "ports/demo",
            ver = "1.0.0",
            files = {
                { "ports/demo/build.lua", "file", false, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" },
            },
        },
        wire = "S19:gcpkg.definition.v1;M4{S5:files;A1[A4[S20:ports/demo/build.lua;S4:file;B0;S64:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855;]]S2:id;S10:ports/demo;S6:schema;I2;S3:ver;S5:1.0.0;}",
        sha = "66168f66109381580608b4ab2d7c52d2554f157583c01567ee532fedd214a1ff",
    },
}

for _, v in ipairs(vectors) do
    local enc = util.canonical_encode(v.domain, v.val)
    check("canonical_encode_v1 wire [" .. v.name .. "]", enc == v.wire, "got: " .. tostring(enc))
    local h = util.canonical_hash(v.domain, v.val)
    check("canonical_hash_v1 SHA-256 [" .. v.name .. "]", h == v.sha, "got: " .. tostring(h))
end

-- Cleanup temp dirs
os.execute("rm -rf '" .. tmpDir .. "' '" .. mechDir .. "' '" .. visRoot .. "'")

print(string.format("test_microkernel_contracts: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
