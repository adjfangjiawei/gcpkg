-- Dispatch on whatever build system the upstream library actually uses.
-- Loads bootstrap primitives (make, autotools) from the microkernel and all
-- higher-level build systems (cmake, meson, gn, python, cargo, go, zig, npm,
-- or custom registry plugins) from versioned build-rule tool ports via
-- `gcpkg.build_rules`.
local detect = require("gcpkg.detect")
local buildRules = require("gcpkg.build_rules")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

local function has_headers(src)
    if fs.isdir(util.join(src, "include")) then
        return true
    end
    for _, entry in ipairs(fs.listdir(src) or {}) do
        if entry:match("%.h$") or entry:match("%.hpp$") or entry:match("%.hh$") or entry:match("%.hxx$") then
            return true
        end
    end
    return false
end

function M.available(src, roots)
    local kind = detect.build_system(src, roots)
    if kind and buildRules.spec_for(kind, roots) then
        return kind, kind
    end
    if has_headers(src) then
        return "header", nil
    end
    return kind, nil
end

function M.all(o)
    local kind, ruleKind = M.available(o.src, o.roots)
    if kind == "header" then
        local incdir = util.join(o.prefix, "include")
        local libdir = util.join(o.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local exec = o.exec or gcpkg.exec
        local srcInc = util.join(o.src, "include")
        if fs.isdir(srcInc) then
            for _, entry in ipairs(fs.listdir(srcInc) or {}) do
                exec({ "cp", "-a", util.join(srcInc, entry), incdir },
                     { cwd = o.src, log = o.log, env = o.env })
            end
        else
            for _, entry in ipairs(fs.listdir(o.src) or {}) do
                if entry:match("%.h$") or entry:match("%.hpp$") or entry:match("%.hh$") or entry:match("%.hxx$") then
                    exec({ "cp", "-a", util.join(o.src, entry), incdir },
                         { cwd = o.src, log = o.log, env = o.env })
                end
            end
        end
        return { compdb_files = {} }
    end
    if not ruleKind then
        error("no automatic adapter for '" .. tostring(kind) ..
              "' in " .. tostring(o.src) ..
              "; specify `kind:` in gcpkg.yaml or write build.lua explicitly")
    end
    local impl = buildRules.load(ruleKind, { store = o.store, roots = o.roots })
    if kind == "make" then
        impl.run(util.merge(o, { cwd = o.cwd or o.src }))
        if o.install_target ~= "" then
            impl.install(util.merge(o, {
                cwd = o.cwd or o.src,
                targets = { o.install_target or "install" },
            }))
        end
        return {}
    end
    return impl.all(o)
end

return M
