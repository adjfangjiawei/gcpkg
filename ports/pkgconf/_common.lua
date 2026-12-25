-- ports/pkgconf/_common.lua
-- Pure behavior-only atomic build factory (ZERO static values in Lua!).
-- All metadata, URLs, SHA-256, macros, and atom specs live in platform_macros.yaml
-- & atoms.yaml. Pipelines delegate to plugins/recipe/atomic.lua bootstrap-family
-- section (audit gate 172): config/atom/lib/cli/meta build + formal_install.
-- Built strictly via plugins/systems/cc[bootstrap] (Boundary #32 & #48: ZERO
-- CMake/Meson/Autotools/pkgconf cycle!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function family_dir_for(ctx)
    local pdir = ctx.port_dir or "."
    if ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml")) then return pdir end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml")) then return ctx.family_dir end
    return util.dirname(pdir)
end

local function atomic_of(ctx)
    local full = util.join(family_dir_for(ctx), "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full)) end
    local macros = yaml.parse(txt) or {}
    return ctx.use((macros.deps or {}).recipe).atomic
end

local function pipeline(kind, key)
    return {
        resolve_inputs = function(ctx) return atomic_of(ctx)["boot_" .. kind .. "_inputs"](ctx, key) end,
        build = function(ctx) return atomic_of(ctx)["boot_" .. kind .. "_build"](ctx, key) end,
        formal_install = function(ctx) return atomic_of(ctx)["boot_" .. kind .. "_formal"](ctx, key) end,
    }
end

function M.config() return pipeline("config") end
function M.atom() return pipeline("atom") end
function M.lib() return pipeline("lib") end
function M.cli(key) return pipeline("cli", key) end
function M.meta() return pipeline("meta") end

return M
