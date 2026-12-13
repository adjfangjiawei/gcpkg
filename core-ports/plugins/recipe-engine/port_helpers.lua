-- gcpkg.port_helpers -- pure microkernel dependency scope & recipe helpers.
--
-- Contains ZERO build-system or package-manager specific logic. Ecosystem
-- helpers (such as prefix formatting or package-config isolation) are resolved
-- dynamically from registered `build_rules` and `channels` plugins via __index.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

local function copy_tree(src, dst)
    if fs.isdir(src) then
        fs.mkdirs(dst)
        for _, name in ipairs(fs.listdir(src) or {}) do
            copy_tree(util.join(src, name), util.join(dst, name))
        end
    elseif fs.isfile(src) then
        fs.mkdirs(util.dirname(dst))
        fs.copy(src, dst)
    end
end

function M.dep_prefix(ctx, name)
    local m = ctx.dep(name)
    assert(m and m.prefix, "missing dependency prefix: " .. tostring(name))
    return m.prefix
end

function M.dep_include(ctx, name, sub)
    local p = M.dep_prefix(ctx, name)
    return sub and util.join(p, "include", sub) or util.join(p, "include")
end

function M.lib_file(ctx, name, lib)
    local m = ctx.dep(name)
    assert(m, "missing dependency: " .. tostring(name))
    for _, d in ipairs(m.libdirs or {}) do
        for _, f in ipairs({ "lib" .. lib .. ".a", "lib" .. lib .. ".so", "lib" .. lib .. ".dylib", lib .. ".lib", "lib" .. lib .. ".dll.a" }) do
            local p = util.join(d, f)
            if fs.isfile(p) then return p end
        end
    end
    error("missing lib" .. lib .. " for dependency " .. tostring(name))
end

function M.direct_prefixes(ctx)
    local out = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        if m.prefix then out[#out + 1] = m.prefix end
    end
    return util.uniq(out)
end

function M.all_prefixes(ctx)
    local out = {}
    for _, m in ipairs(ctx.all_dependencies or {}) do
        if m.prefix then out[#out + 1] = m.prefix end
    end
    return util.uniq(out)
end

function M.direct_path_list(ctx, field, sep)
    local out = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        for _, p in ipairs(m[field] or {}) do out[#out + 1] = p end
    end
    return table.concat(util.uniq(out), sep or ";")
end

function M.path_list(ctx, field, sep)
    return M.direct_path_list(ctx, field, sep)
end

function M.all_path_list(ctx, field, sep)
    local out = {}
    for _, m in ipairs(ctx.all_dependencies or {}) do
        for _, p in ipairs(m[field] or {}) do out[#out + 1] = p end
    end
    return table.concat(util.uniq(out), sep or ";")
end

function M.dep_include_flags(ctx, name)
    local m = ctx.dep(name)
    assert(m, "missing dependency: " .. tostring(name))
    local out = {}
    for _, p in ipairs(m.includes or {}) do out[#out + 1] = "-I" .. p end
    return table.concat(out, " ")
end

function M.dep_include_dirs(ctx, name, sep)
    local m = ctx.dep(name)
    assert(m, "missing dependency: " .. tostring(name))
    return table.concat(util.uniq(m.includes or {}), sep or ";")
end

function M.enable_source_wrap_proxy(ctx)
    local okP, proxyMod = pcall(require, "gcpkg.proxy")
    if okP and proxyMod and type(proxyMod.env) == "function" then
        for k, v in pairs(proxyMod.env(ctx.env) or {}) do
            ctx.env[k] = v
        end
    end
end

local function direct_values(ctx, field)
    local out = {}
    for _, m in ipairs(ctx.dependencies or {}) do
        for _, value in ipairs(m[field] or {}) do
            out[#out + 1] = value
        end
    end
    return util.uniq(out)
end

function M.flags(ctx)
    local cflags, ldflags = {}, {}
    for _, i in ipairs(direct_values(ctx, "includes")) do
        cflags[#cflags + 1] = "-I" .. i
    end
    for _, d in ipairs(direct_values(ctx, "defines")) do
        cflags[#cflags + 1] = "-D" .. d
    end
    for _, d in ipairs(direct_values(ctx, "libdirs")) do
        ldflags[#ldflags + 1] = "-L" .. d
    end
    return table.concat(cflags, " "), table.concat(ldflags, " ")
end

function M.license(ctx, files)
    local doc = util.join(ctx.prefix, "share", "doc", ctx.name)
    fs.mkdirs(doc)
    local copied = 0
    for _, f in ipairs(files) do
        local p = util.join(ctx.src, f)
        if fs.isfile(p) or fs.isdir(p) then
            copy_tree(p, util.join(doc, util.basename(p)))
            copied = copied + 1
        end
    end
    assert(copied > 0, "no license files installed for " .. ctx.name)
end

function M.clean_build(ctx)
    fs.rm(ctx.build_dir)
    fs.mkdirs(ctx.build_dir)
end

return setmetatable(M, {
    __index = function(_, key)
        if type(key) ~= "string" then return nil end
        local okBr, buildRules = pcall(require, "gcpkg.build_rules")
        if okBr and buildRules and type(buildRules.resolve_helper) == "function" then
            local fn = buildRules.resolve_helper(key)
            if fn then return fn end
        end
        local okCh, channels = pcall(require, "gcpkg.channels")
        if okCh and channels and type(channels.resolve_helper) == "function" then
            local fn = channels.resolve_helper(key)
            if fn then return fn end
        end
        return nil
    end,
})
