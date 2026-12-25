-- ports/gcc--gnu/_common.lua
-- Pure behavior-only component factory (Red Line 5: ZERO static values in Lua).
-- Static truth: facts.yaml (components, extract_paths, dependency edges) and
-- platform_macros.yaml (compile face, defaults, third-party boundary rulings).
-- ALL pipelines delegate to plugins/recipe/atomic.lua (audit gate 172):
--   kind lib  -> atomic.build_atomic_lib  (real multi-TU compile + ar archive)
--   kind tool -> atomic.build_atomic_exe  (real multi-TU compile + link)
--   kind data -> source-payload staging   (generator sources are data atoms; their
--               real-compile proof lives in tools/verify/gcc_flat_buildcheck.py)
-- Component/meta pipeline implementations (component_inputs/build_component/
-- formal_component/family_meta_inputs/build_family_meta/formal_family_meta)
-- live in plugins/recipe/atomic.lua; this file stays a thin behavior factory.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function family_dir_for(ctx)
    local pdir = ctx.port_dir or "."
    if ctx.fs and ctx.fs.isfile(util.join(pdir, "facts.yaml")) then return pdir end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "facts.yaml")) then
        return ctx.family_dir
    end
    return util.dirname(pdir)
end

local function atomic_of(ctx)
    local p = util.join(family_dir_for(ctx), "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(p) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(p)) end
    local macros = yaml.parse(txt) or {}
    return ctx.use((macros.deps or {}).recipe).atomic
end

function M.component()
    return {
        resolve_inputs = function(ctx) return atomic_of(ctx).component_inputs(ctx) end,
        build = function(ctx) return atomic_of(ctx).build_component(ctx) end,
        formal_install = function(ctx) return atomic_of(ctx).formal_component(ctx) end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx) return atomic_of(ctx).family_meta_inputs(ctx) end,
        build = function(ctx) return atomic_of(ctx).build_family_meta(ctx) end,
        formal_install = function(ctx) return atomic_of(ctx).formal_family_meta(ctx) end,
    }
end

return M
