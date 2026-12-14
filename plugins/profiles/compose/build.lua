-- Pure logic build & deep formal verification for plugins/profiles/compose (zero static values in Lua).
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

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,
    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local osSvc = ctx.service("os")
        local archSvc = ctx.service("arch")
        local libcSvc = ctx.service("libc")
        local stdlibSvc = ctx.service("stdlib")
        if not osSvc or not archSvc or not libcSvc or not stdlibSvc then
            error("E_PROFILE_INCOMPLETE: plugins/profiles/compose requires @os, @arch, @libc, and @stdlib services in scope")
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            os = osSvc.facts and osSvc.facts.os,
            arch = archSvc.facts and archSvc.facts.arch,
            libc = libcSvc.facts and libcSvc.facts.runtime,
            stdlib = stdlibSvc.facts and stdlibSvc.facts.runtime,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local prof = vctx.api.compose(vctx.target_facts)
        vctx.check(type(prof) == "table" and type(prof.id) == "string" and not prof.id:find("nil", 1, true),
            "profiles.compose: synthesizes non-nil orthogonal profile id", prof and prof.id)
        vctx.check(type(prof.llvm_triple) == "string" and prof.llvm_triple ~= "",
            "profiles.compose: synthesizes llvm_triple", prof and prof.llvm_triple)
        vctx.check(type(prof.stdlib) == "string" and prof.stdlib ~= "",
            "profiles.compose: populates stdlib from @stdlib facts.runtime", prof and prof.stdlib)
        local cm = vctx.api.cmake_defines(prof)
        vctx.check(type(cm) == "table" and #cm == 2, "profiles.cmake_defines: emits system name & processor", tostring(#(cm or {})))
        if fv.parse_spec_in then
            local p = vctx.api.parse_target_spec(fv.parse_spec_in)
            vctx.check(p.os == fv.expect_parsed_os and p.api_level == fv.expect_parsed_api,
                "profiles.parse_target_spec: parses comma-separated target spec", p.os)
        end
    end,
}
