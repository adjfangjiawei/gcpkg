-- gcpkg.worker_init -- Minimal bootstrapper for C++ Scheduler parallel worker VMs.
-- Enforces `_G.GCPKG_WORKER_VM = true` (already set by Scheduler.cpp) and configures
-- write boundary from the parent VM's store root without activating any uninstalled code.
local paths = require("gcpkg.paths")
local safety = require("gcpkg.safety")
local M = {}

function M.init(opts)
    opts = opts or {}
    _G.GCPKG_WORKER_VM = true
    if opts.safety_state then
        safety.import_state(opts.safety_state)
    end
    if opts.store_root and opts.store_root ~= "" then
        paths.configure(opts.store_root)
        safety.configure({ store_root = opts.store_root })
    end
    for _, r in ipairs(opts.allow_roots or {}) do
        paths.allow_root(r)
    end
    _G.GCPKG_WORKER_SNAPSHOT = {
        store_root = opts.store_root,
        manifest_keys = opts.manifest_keys or {},
    }
    return true
end

return M
