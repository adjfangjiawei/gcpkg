-- Pure logic build & formal verification for binfmt plugin (zero static values in Lua).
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

local function from_hex(h)
    return (tostring(h or ""):gsub("%x%x", function(b) return string.char(tonumber(b, 16)) end))
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,
    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        for _, c in ipairs(fv.valid_cases or {}) do
            local parsed = vctx.api.parse_bytes(from_hex(c.hex))
            vctx.check(type(parsed) == "table", "binfmt.parse[" .. tostring(c.id) .. "]: decoded", type(parsed))
            vctx.check(parsed.binfmt == c.expect_binfmt, "binfmt.parse[" .. tostring(c.id) .. "]: binfmt", parsed.binfmt)
            vctx.check(parsed.bits == c.expect_bits, "binfmt.parse[" .. tostring(c.id) .. "]: bits", parsed.bits)
            vctx.check(parsed.endian == c.expect_endian, "binfmt.parse[" .. tostring(c.id) .. "]: endian", parsed.endian)
            vctx.check(parsed.arch == c.expect_arch, "binfmt.parse[" .. tostring(c.id) .. "]: arch", parsed.arch)
        end
        if fv.invalid_hex then
            local bad = vctx.api.parse_bytes(from_hex(fv.invalid_hex))
            vctx.check(bad == nil, "binfmt.parse: rejects invalid magic bytes", tostring(bad))
        end
    end,
}
