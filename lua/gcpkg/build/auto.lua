-- Dispatch on whatever build system the upstream library actually uses.
-- Supports cmake, meson, autotools, make, cargo, gn, python, and pure
-- header-only trees (fallback when an include/ directory or headers exist).
local detect = require("gcpkg.detect")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local M = {}

local MODULES = {
    cmake = "gcpkg.build.cmake",
    meson = "gcpkg.build.meson",
    autotools = "gcpkg.build.autotools",
    make = "gcpkg.build.make",
    cargo = "gcpkg.build.cargo",
    go = "gcpkg.build.go",
    zig = "gcpkg.build.zig",
    npm = "gcpkg.build.npm",
    gn = "gcpkg.build.gn",
    python = "gcpkg.build.python",
}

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

function M.available(src)
    local kind = detect.build_system(src)
    if kind and MODULES[kind] then
        return kind, MODULES[kind]
    end
    if has_headers(src) then
        return "header", nil
    end
    return kind, nil
end

function M.all(o)
    local kind, module = M.available(o.src)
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
    if not module then
        error("no automatic adapter for '" .. tostring(kind) ..
              "' in " .. tostring(o.src) ..
              "; specify `kind:` in gcpkg.yaml or write build.lua explicitly")
    end
    local impl = require(module)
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
