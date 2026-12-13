-- LLVM/Clang toolchain driver & native plugin builder (`core-ports/toolchains/llvm-project/plugin.lua`).
-- Static driver metadata is declared in sibling `features.yaml` (`toolchain_driver:`).
local M = {}

function M.activate(bus, dir, portId)
    local yaml = require("gcpkg.yaml")
    local fspec = yaml.parse_file(dir .. "/features.yaml") or {}
    local meta = type(fspec.toolchain_driver) == "table" and fspec.toolchain_driver or {}
    local drvName = tostring(meta.name or "clang")

    local drv = nil
    local function get_drv()
        if not drv then
            local prev = _G.GCPKG_PORT_DIR
            _G.GCPKG_PORT_DIR = dir
            drv = gcpkg.sys.loadchunk(dir .. "/driver.lua")
            _G.GCPKG_PORT_DIR = prev
        end
        return drv
    end

    local entry = {}
    for k, v in pairs(meta) do entry[k] = v end
    entry.name = drvName
    entry.port = portId
    entry.dir = dir
    entry.load = get_drv
    local svcPrio = tonumber(meta.service_priority) or 100
    bus.register_service("toolchain_driver", drvName, entry, { priority = svcPrio, port_id = portId, port_dir = dir })

    bus.register_service("native_plugin_builder", drvName, {
        name = drvName,
        available = function()
            local tc = require("gcpkg.toolchain")
            local ok, cc = pcall(tc.compiler, "cc")
            return ok and type(cc) == "string" and cc ~= ""
        end,
        compile_shared_plugin = function(opts)
            local tc = require("gcpkg.toolchain")
            return get_drv().compile_shared_plugin(opts, tc)
        end,
    }, { priority = svcPrio, port_id = portId, port_dir = dir })
end

return M
