-- ports/llvm-project/_common.lua
-- Pure behavior-only thin component factory (Red Line 5: ZERO static values in Lua).
-- Static truth: facts.yaml (~140 atom specs, deps, artifacts) and platform_macros.yaml
-- (config-header macro matrix, third-party feature rulings).
-- Gate 172 thin-factory split: this file stays <=110 lines; the full multi-mode
-- pipeline (external/apt-llvm/10-OS channels/source direct-compile loop, config
-- header rendering, stage_libs real-compile loop) lives in _pipeline.lua, loaded
-- via the sandbox load_local mechanism (same pattern as plugins/recipe/plugin.lua).
-- All pipelines delegate: kind lib/tool/config/rt -> source mode direct compile
-- (g++ -std=c++17 + ar, no cmake/clang; BOUNDARY markers for non-compilable faces);
-- external/apt-llvm/channel modes -> host-binding/channel plugins.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function pipeline_of(ctx)
    local pdir = ctx.port_dir or "."
    local p = util.join(pdir, "_pipeline.lua")
    if ctx.fs and ctx.fs.isfile(p) then
        return load_local("_pipeline.lua")
    end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "_pipeline.lua")) then
        return load_local("_pipeline.lua")
    end
    return load_local("_pipeline.lua")
end

function M.component()
    local factory = {}
    function factory.resolve_inputs(ctx) return pipeline_of(ctx).component().resolve_inputs(ctx) end
    function factory.build(ctx) return pipeline_of(ctx).component().build(ctx) end
    function factory.formal_install(ctx) return pipeline_of(ctx).component().formal_install(ctx) end
    return factory
end

function M.meta()
    return load_local("_pipeline.lua").meta()
end

return M
