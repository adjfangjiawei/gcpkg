-- gcpkg.syspkg -- thin microkernel compatibility facade over `gcpkg.channels`.
--
-- ZERO OS package managers are hardcoded in the microkernel. All OS install
-- channels (`apt`, `dnf`, `pacman`, `apk`, `zypper`, `nix`, `brew`, `macports`,
-- `winget`, `scoop`, `choco`, `pkg`, `flatpak`, `snap`, and any future channel)
-- live as versioned ports under `core-ports/channels/<name>/` declared in
-- `core-ports/channels/install-channels.yaml`.
local channels = require("gcpkg.channels")

local M = {}

function M.detect_platform()
    return channels.detect_platform()
end

function M.probe(manager, opts)
    return channels.probe(manager, opts)
end

function M.detect_manager(roots)
    return channels.detect_os_channel(roots)
end

function M.selected_feature(enabledFeatures, roots)
    return channels.selected_os_feature(enabledFeatures, roots)
end

function M.install(manager, pkgSpec, opts)
    return channels.install_pkg(manager, pkgSpec, opts)
end

-- Dynamic read-only view of registered OS channel names for legacy callers.
M.MANAGERS = setmetatable({}, {
    __index = function(_, k)
        local spec = channels.spec_for(k)
        if spec and spec.kind == "os" then
            local ok, mod = pcall(channels.load, k, { direct = true })
            if ok then return mod end
        end
        return nil
    end,
})

return M
