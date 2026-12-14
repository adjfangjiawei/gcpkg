-- OpenOCD Bare-Metal/RTOS MCU Flash & Remote HIL Plugin (`plugins/flash/openocd`) (Boundaries #75, #77).
-- Resolves `openocd` strictly from installed `ports/openocd` (ZERO microkernel flash primitives),
-- brace-quotes Tcl arguments against whitespace & Tcl command injection, and validates ports/addresses.
local util = require("gcpkg.util")
local log = require("gcpkg.log")

local function tcl_quote_path(p)
    local norm = tostring(p or ""):gsub("\\", "/")
    if norm == "" or norm:match("[{}\r\n%z]") then
        error("flash/openocd: unsafe path containing Tcl brace/control characters: " .. norm)
    end
    return "{" .. norm .. "}"
end

local function validate_cfg_arg(val, label)
    local s = tostring(val or "")
    if s == "" or s:sub(1, 1) == "-" or s:match('[;{}%[%]$"\r\n%z]') then
        error("flash/openocd: invalid " .. tostring(label or "config") .. ": " .. s)
    end
    return s
end

local function validate_address(addr)
    local s = util.trim(tostring(addr or ""))
    if not (s:match("^0[xX]%x+$") or s:match("^%d+$")) then
        error("flash/openocd: invalid flash address (expected hex 0x... or decimal): " .. s)
    end
    return s
end

local function validate_port(p)
    local n = tonumber(p)
    if not n or n ~= math.floor(n) or n < 1 or n > 65535 then
        error("flash/openocd: invalid TCP port (expected 1..65535): " .. tostring(p))
    end
    return tostring(n)
end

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
                for _, name in ipairs(isWin and { "openocd.exe", "openocd.cmd", "openocd" } or { "openocd" }) do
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
                cmd[#cmd + 1] = validate_cfg_arg(opts.interface, "interface")
            end
            if opts.target then
                cmd[#cmd + 1] = "-f"
                cmd[#cmd + 1] = validate_cfg_arg(opts.target, "target")
            end
            for _, cfg in ipairs(opts.configs or {}) do
                cmd[#cmd + 1] = "-f"
                cmd[#cmd + 1] = validate_cfg_arg(cfg, "config")
            end
            local addr = opts.address and (" " .. validate_address(opts.address)) or ""
            local progCmd = "program " .. tcl_quote_path(firmware) .. addr ..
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
            if opts.interface then cmd[#cmd + 1] = "-f"; cmd[#cmd + 1] = validate_cfg_arg(opts.interface, "interface") end
            if opts.target then cmd[#cmd + 1] = "-f"; cmd[#cmd + 1] = validate_cfg_arg(opts.target, "target") end
            for _, cfg in ipairs(opts.configs or {}) do
                cmd[#cmd + 1] = "-f"
                cmd[#cmd + 1] = validate_cfg_arg(cfg, "config")
            end
            if opts.gdb_port then
                cmd[#cmd + 1] = "-c"
                cmd[#cmd + 1] = "gdb_port " .. validate_port(opts.gdb_port)
            end
            return cmd
        end

        local api = {
            name = "openocd",
            openocd_bin = openocd_bin,
            scripts_dir = scripts_dir,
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
