-- OpenOCD Bare-Metal/RTOS MCU Flash & Remote HIL Plugin (`plugins/flash/openocd`) (Boundaries #75, #77).
-- Resolves `openocd` strictly from installed `ports/openocd` (ZERO microkernel flash primitives).
local util = require("gcpkg.util")
local log = require("gcpkg.log")

return {
    init = function(scope, _)
        local fs = scope:fs()
        local ocdDep = scope:dep("ports/openocd")
        local isWin = (util.path_sep() == ";")

        local function openocd_bin()
            if ocdDep and type(ocdDep.bin_map) == "table" and ocdDep.bin_map.openocd then
                return ocdDep.bin_map.openocd
            end
            if ocdDep and ocdDep.prefix then
                for _, name in ipairs(isWin and { "openocd.exe", "openocd" } or { "openocd" }) do
                    local cand = util.join(ocdDep.prefix, "bin", name)
                    if fs.isfile(cand) then return cand end
                end
            end
            error("E_HOST_TOOL_FORBIDDEN: openocd binary not found in installed ports/openocd")
        end

        local function scripts_dir()
            if ocdDep and ocdDep.prefix then
                local d = util.join(ocdDep.prefix, "share", "openocd", "scripts")
                if fs.isdir(d) then return d end
            end
            return nil
        end

        local function flash(opts)
            opts = opts or {}
            local firmware = assert(opts.firmware, "flash/openocd: missing firmware (.elf/.bin/.hex)")
            if not fs.isfile(firmware) then
                error("flash/openocd: firmware file not found: " .. tostring(firmware))
            end
            local cmd = { openocd_bin() }
            local sdir = scripts_dir()
            if sdir then
                cmd[#cmd + 1] = "-s"
                cmd[#cmd + 1] = sdir
            end
            if opts.interface then
                cmd[#cmd + 1] = "-f"
                cmd[#cmd + 1] = tostring(opts.interface)
            end
            if opts.target then
                cmd[#cmd + 1] = "-f"
                cmd[#cmd + 1] = tostring(opts.target)
            end
            for _, cfg in ipairs(opts.configs or {}) do
                cmd[#cmd + 1] = "-f"
                cmd[#cmd + 1] = tostring(cfg)
            end
            local addr = opts.address and (" " .. tostring(opts.address)) or ""
            local progCmd = "program " .. tostring(firmware):gsub("\\", "/") .. addr ..
                (opts.verify ~= false and " verify" or "") ..
                (opts.reset ~= false and " reset" or "") .. " exit"
            cmd[#cmd + 1] = "-c"
            cmd[#cmd + 1] = progCmd
            log.step("flashing MCU firmware via OpenOCD: " .. util.basename(firmware))
            return scope:exec(cmd, { log = opts.log, clean_env = true })
        end

        local function gdb_server_cmd(opts)
            opts = opts or {}
            local cmd = { openocd_bin() }
            local sdir = scripts_dir()
            if sdir then cmd[#cmd + 1] = "-s"; cmd[#cmd + 1] = sdir end
            if opts.interface then cmd[#cmd + 1] = "-f"; cmd[#cmd + 1] = tostring(opts.interface) end
            if opts.target then cmd[#cmd + 1] = "-f"; cmd[#cmd + 1] = tostring(opts.target) end
            if opts.gdb_port then
                cmd[#cmd + 1] = "-c"
                cmd[#cmd + 1] = "gdb_port " .. tostring(opts.gdb_port)
            end
            return cmd
        end

        local api = {
            name = "openocd",
            openocd_bin = openocd_bin,
            flash = flash,
            gdb_server_cmd = gdb_server_cmd,
        }
        return {
            api = api,
            services = {
                flash = { openocd = { name = "openocd", impl = api, priority = 10 } },
            },
        }
    end,
}
