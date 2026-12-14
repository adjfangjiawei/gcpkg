-- Pure logic build & deep formal verification for plugins/toolchain/c-toolchain (zero static values in Lua).
local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

local function load_facts(ctx)
    if type(ctx.read_yaml) == "function" then
        for _, f in ipairs(declared_files(ctx)) do
            if type(f) == "string" and f:match("%.yaml$") then return ctx.read_yaml(f) or {} end
        end
    end
    return {}
end

local function list_has_pattern(list, needle)
    for _, item in ipairs(list or {}) do
        if tostring(item):find(tostring(needle), 1, true) then return true end
    end
    return false
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,

    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,

    formal_install = function(ctx)
        local profileApi = ctx.use("@profile")
        local driver = ctx.use("@c-driver")
        local compdbApi = ctx.use("plugins/toolchain/compdb")
        local hasPc = ctx.has("plugins/toolchain/pkgconfig")
        local pcApi = hasPc and ctx.use("plugins/toolchain/pkgconfig") or nil

        local cc = driver.compiler("cc")
        local cxx = driver.compiler("cxx")
        local pcBin = pcApi and pcApi.pkgconf_bin() or nil
        local prof = profileApi.compose(ctx.target_facts)

        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            driver = driver.name,
            cc = cc,
            cxx = cxx,
            pkgconf = pcBin,
            profile = prof and prof.id,
            has_compdb = (compdbApi ~= nil),
        }, "ok")
        return {
            scope = "store",
            portable = true,
            plugin_entry = pluginEntry,
            compiler_family = driver.abi_family or driver.name,
            target_profile = prof and prof.id,
        }
    end,

    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local cc = vctx.api.compiler("cc")
        local cxx = vctx.api.compiler("cxx")
        vctx.check(type(cc) == "string" and cc ~= "", "c-toolchain.compiler(cc): grounded binary", cc)
        vctx.check(type(cxx) == "string" and cxx ~= "", "c-toolchain.compiler(cxx): grounded binary", cxx)

        local prof = vctx.api.target_profile(vctx.target_facts)
        vctx.check(type(prof) == "table" and prof.id ~= nil and not tostring(prof.id):find("nil", 1, true),
            "c-toolchain.target_profile: complete composed profile", prof and prof.id)

        local fakeCtx = {
            key = fv.key,
            build_dir = fv.build_dir,
            store = { compdb = fv.compdb_dir, build = fv.build_dir },
            target_facts = vctx.target_facts,
            deps = function() return {} end,
        }
        local env, info = vctx.api.build_env(fakeCtx, {})
        vctx.check(type(env) == "table" and type(env.CC) == "string" and env.CC ~= "", "c-toolchain.build_env: emits CC wrapper", env and env.CC)
        vctx.check(type(env.CXX) == "string" and env.CXX ~= "", "c-toolchain.build_env: emits CXX wrapper", env and env.CXX)
        vctx.check(type(info) == "table" and info.real_cc ~= nil, "c-toolchain.build_env: tracks real_cc", info and info.real_cc)

        local mixRes = vctx.api.check_graph(fv.static_mix_nodes or {})
        vctx.check(mixRes.compatible == false and list_has_pattern(mixRes.errors, fv.expect_static_mix_code),
            "c-toolchain.check_graph: rejects static compiler-family mix", table.concat(mixRes.errors or {}, "; "))

        local diaRes = vctx.api.check_graph(fv.diamond_nodes or {})
        vctx.check(diaRes.compatible == false and list_has_pattern(diaRes.errors, fv.expect_diamond_code),
            "c-toolchain.check_graph: rejects incompatible link-group diamond", table.concat(diaRes.errors or {}, "; "))

        local cleanRes = vctx.api.check_graph(fv.clean_nodes or {})
        vctx.check(cleanRes.compatible == true, "c-toolchain.check_graph: accepts static+shared cross-family graph",
            table.concat(cleanRes.errors or {}, "; "))
    end,
}
