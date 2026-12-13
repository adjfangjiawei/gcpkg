-- Microkernel bootstrap.
--
-- `gcpkg` is the sandbox-wide table created by the C++ runtime; `gcpkg.sys`
-- holds the minimal audited OS primitives. This bootstrapper installs the
-- pure generic extension bus (`gcpkg.bus`), activates plugin ports, and
-- dispatches CLI execution — with ZERO hardcoded compilers, ABIs, downloaders,
-- build systems, or domain subsystems.
local bus = require("gcpkg.bus")
bus.install_loader()
bus.activate_roots()

local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local exec = require("gcpkg.exec")

gcpkg.bus = bus
gcpkg.util = util
gcpkg.path = util.join
gcpkg.fs = fs
gcpkg.log = require("gcpkg.log")
gcpkg.abi = require("gcpkg.abi")
gcpkg.plugins = require("gcpkg.plugins")
gcpkg.runner = require("gcpkg.runner")
gcpkg.exec = exec.run
gcpkg.capture = exec.capture
gcpkg.have = exec.have
gcpkg.json = require("gcpkg.json")
gcpkg.yaml = require("gcpkg.yaml")
gcpkg.features = require("gcpkg.features")
gcpkg.store = require("gcpkg.store")
gcpkg.graph = require("gcpkg.graph")

-- Lazily resolve optional domain modules registered by plugin ports when accessed
-- via `gcpkg.<name>` (keeps 100% compatibility with existing port build scripts
-- without baking domain modules into the microkernel).
setmetatable(gcpkg, {
    __index = function(self, key)
        if type(key) ~= "string" then return nil end
        local modName = "gcpkg." .. key
        if bus._modules[modName] ~= nil then
            local ok, mod = pcall(require, modName)
            if ok and mod ~= nil then
                rawset(self, key, mod)
                return mod
            end
        end
        return nil
    end,
})

-- Bind `gcpkg.sys.compiler` dynamically if a compiler service plugin is present.
gcpkg.sys.compiler = function(kind)
    local ok, mod = pcall(require, "gcpkg.toolchain")
    if ok and mod and type(mod.compiler) == "function" then
        return mod.compiler(kind)
    end
    error("gcpkg.sys.compiler: no compiler provider plugin activated")
end

-- Import another port's `build.lua` as a normal Lua value inside the sandbox.
gcpkg.import = function(name)
    local port = require("gcpkg.port")
    local dir = port.find(name)
    if not dir then
        error("gcpkg.import: port '" .. tostring(name) .. "' not found")
    end
    local fspec = port.features_file(dir) or {}
    local prevDir, prevMeta = _G.GCPKG_PORT_DIR, _G.GCPKG_PORT_META
    _G.GCPKG_PORT_DIR = dir
    _G.GCPKG_PORT_META = fspec
    local ok, mod = pcall(gcpkg.sys.loadchunk, util.join(dir, "build.lua"))
    _G.GCPKG_PORT_DIR = prevDir
    _G.GCPKG_PORT_META = prevMeta
    if not ok then error(mod, 0) end
    return mod
end

local M = {}

function M.run(args)
    local cli = require("gcpkg.cli")
    local ok, result = pcall(cli.main, args)
    if not ok then
        gcpkg.log.error(tostring(result))
        return 1
    end
    return result or 0
end

return M
