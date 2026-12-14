-- Unified Ultra-Fine Atomic Build Engine for `ports/openocd/*` (v0.12.0, Redline 6 / §7.0 / §7.3).
-- Architecture (ZERO GNU Autotools `./configure`, ZERO `bin2char.sh`/`od`/`sed`/`tclsh`!):
--   L0 `config`              : pure-platform `config.h`, pure-Lua `src/startup_tcl.inc`, headers & `tcl/` scripts
--   L1 `jimtcl`              : embedded Jim Tcl interpreter (`libjim.a`) with pure-Lua static extension generator
--   L1 `libjaylink`          : SEGGER J-Link library (`libjaylink.a`) linking owning `sys-ports/libusb/libusb-1.0`
--   L1 `helper`              : command, config, log, fileio, binarybuffer, jep106, jim-nvp, time_support
--   L1 `transport-protocols` : transport, svf, xsvf, pld (xilinx/virtex2), rtt
--   L2 `jtag-core`           : adapter, core, commands, interface(s), tcl, swim, hla/*, aice/*
--   L2 `jtag-drivers`        : USB/FTDI/ST-Link/CMSIS-DAP-USB/J-Link/XDS110/ESP-USB-JTAG/bitbang drivers
--   L2 `target-core`         : target, algorithm, register, image, breakpoints, semihosting, smp, rtt, trace
--   L2 `target-arm`          : ARMv4/5/6/7-M/7-A/8-A, Cortex-M/A, AArch64, ADI v5 DAP/SWD/JTAG, CoreSight
--   L2 `target-riscv`        : RISC-V 0.11/0.13 debug module, program buffer, batching & semihosting
--   L2 `target-xtensa-esp`   : Xtensa & Espressif ESP32 / ESP32-S2 / ESP32-S3 targets
--   L2 `target-{avr,mips32,mips64,nds32-core,nds32-v3,openrisc-core,openrisc-tap,arc,x86-quark,dsp56k,esirisc}`: split <=5-file target atoms
--   L2 `flash-nor`           : NOR flash core + all 70 MCU NOR flash drivers
--   L2 `flash-nand`          : NAND flash core, ECC + all 15 NAND drivers
--   L2 `rtos`                : FreeRTOS, Zephyr, ThreadX, NuttX, ChibiOS, RIOT, uCOS-III, eCos, MQX, Linux
--   L2 `server`              : GDB, Telnet, Tcl, RTT & IPDBG servers
--   L3 `cli`                 : `main.c` + `openocd.c` + `hello.c` linking all atoms -> `bin/openocd`
--   Root `ports/openocd`     : Stage-0 external / OS channels (`apt`/`dnf`/`brew`/`pacman`) or zero-rebuild umbrella
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local STARTUP_TCL_ORDER = {
    "src/helper/startup.tcl",
    "src/jtag/startup.tcl",
    "src/target/startup.tcl",
    "src/server/startup.tcl",
    "src/flash/startup.tcl",
}

local ATOM_SOURCES = {
    ["helper"] = {
        "src/helper/binarybuffer.c", "src/helper/options.c", "src/helper/time_support_common.c",
        "src/helper/configuration.c", "src/helper/log.c", "src/helper/command.c",
        "src/helper/time_support.c", "src/helper/replacements.c", "src/helper/fileio.c",
        "src/helper/util.c", "src/helper/jep106.c", "src/helper/jim-nvp.c",
    },
    ["transport-protocols"] = {
        "src/transport/transport.c",
        "src/svf/svf.c",
        "src/xsvf/xsvf.c",
        "src/pld/pld.c", "src/pld/xilinx_bit.c", "src/pld/virtex2.c",
        "src/rtt/rtt.c", "src/rtt/tcl.c",
    },
    ["jtag-core"] = {
        "src/jtag/adapter.c", "src/jtag/commands.c", "src/jtag/core.c",
        "src/jtag/interface.c", "src/jtag/interfaces.c", "src/jtag/tcl.c", "src/jtag/swim.c",
        "src/jtag/hla/hla_transport.c", "src/jtag/hla/hla_tcl.c",
        "src/jtag/hla/hla_interface.c", "src/jtag/hla/hla_layout.c",
        "src/jtag/aice/aice_transport.c", "src/jtag/aice/aice_interface.c",
        "src/jtag/aice/aice_port.c", "src/jtag/aice/aice_usb.c", "src/jtag/aice/aice_pipe.c",
    },
    ["jtag-drivers"] = {
        "src/jtag/drivers/driver.c", "src/jtag/drivers/libusb_helper.c",
        "src/jtag/drivers/bitbang.c", "src/jtag/drivers/dummy.c", "src/jtag/drivers/remote_bitbang.c",
        "src/jtag/drivers/ftdi.c", "src/jtag/drivers/mpsse.c",
        "src/jtag/drivers/stlink_usb.c", "src/jtag/drivers/ti_icdi_usb.c", "src/jtag/drivers/nulink_usb.c",
        "src/jtag/drivers/cmsis_dap.c", "src/jtag/drivers/cmsis_dap_usb_bulk.c",
        "src/jtag/drivers/jlink.c", "src/jtag/drivers/esp_usb_jtag.c",
        "src/jtag/drivers/xds110.c", "src/jtag/drivers/kitprog.c",
        "src/jtag/drivers/osbdm.c", "src/jtag/drivers/opendous.c", "src/jtag/drivers/usbprog.c",
        "src/jtag/drivers/rlink.c", "src/jtag/drivers/rlink_speed_table.c",
        "src/jtag/drivers/ulink.c", "src/jtag/drivers/arm-jtag-ew.c", "src/jtag/drivers/buspirate.c",
        "src/jtag/drivers/jtag_vpi.c", "src/jtag/drivers/vdebug.c", "src/jtag/drivers/jtag_dpi.c",
        "src/jtag/drivers/vsllink.c", "src/jtag/drivers/versaloon/versaloon.c",
        "src/jtag/drivers/versaloon/usbtoxxx/usbtogpio.c",
        "src/jtag/drivers/versaloon/usbtoxxx/usbtojtagraw.c",
        "src/jtag/drivers/versaloon/usbtoxxx/usbtoswd.c",
        "src/jtag/drivers/versaloon/usbtoxxx/usbtopwr.c",
        "src/jtag/drivers/versaloon/usbtoxxx/usbtoxxx.c",
    },
    ["target-core"] = {
        "src/target/algorithm.c", "src/target/register.c", "src/target/image.c",
        "src/target/breakpoints.c", "src/target/target.c", "src/target/target_request.c",
        "src/target/testee.c", "src/target/semihosting_common.c", "src/target/smp.c",
        "src/target/rtt.c", "src/target/hla_target.c", "src/target/trace.c",
    },
    ["target-arm"] = {
        "src/target/arm_dpm.c", "src/target/arm_jtag.c", "src/target/arm_disassembler.c",
        "src/target/arm_simulator.c", "src/target/arm_semihosting.c", "src/target/arm_adi_v5.c",
        "src/target/arm_dap.c", "src/target/armv7a_cache.c", "src/target/armv7a_cache_l2x.c",
        "src/target/adi_v5_dapdirect.c", "src/target/adi_v5_jtag.c", "src/target/adi_v5_swd.c",
        "src/target/embeddedice.c", "src/target/etb.c", "src/target/etm.c", "src/target/etm_dummy.c",
        "src/target/arm_tpiu_swo.c", "src/target/arm_cti.c",
        "src/target/armv4_5.c", "src/target/armv4_5_mmu.c", "src/target/armv4_5_cache.c",
        "src/target/arm7_9_common.c", "src/target/arm7tdmi.c", "src/target/arm720t.c",
        "src/target/arm9tdmi.c", "src/target/arm920t.c", "src/target/arm966e.c",
        "src/target/arm946e.c", "src/target/arm926ejs.c", "src/target/feroceon.c",
        "src/target/fa526.c", "src/target/xscale.c",
        "src/target/arm11.c", "src/target/arm11_dbgtap.c",
        "src/target/armv7m.c", "src/target/armv7m_trace.c", "src/target/cortex_m.c",
        "src/target/armv7a.c", "src/target/armv7a_mmu.c", "src/target/cortex_a.c",
        "src/target/ls1_sap.c", "src/target/mem_ap.c",
        "src/target/armv8_dpm.c", "src/target/armv8_opcodes.c", "src/target/aarch64.c",
        "src/target/a64_disassembler.c", "src/target/armv8.c", "src/target/armv8_cache.c",
    },
    ["target-riscv"] = {
        "src/target/riscv/batch.c", "src/target/riscv/program.c",
        "src/target/riscv/riscv-011.c", "src/target/riscv/riscv-013.c",
        "src/target/riscv/riscv.c", "src/target/riscv/riscv_semihosting.c",
    },
    ["target-xtensa-esp"] = {
        "src/target/xtensa/xtensa.c", "src/target/xtensa/xtensa_chip.c",
        "src/target/xtensa/xtensa_debug_module.c",
        "src/target/espressif/esp_xtensa.c", "src/target/espressif/esp_xtensa_smp.c",
        "src/target/espressif/esp_xtensa_semihosting.c", "src/target/espressif/esp32.c",
        "src/target/espressif/esp32s2.c", "src/target/espressif/esp32s3.c",
        "src/target/espressif/esp_semihosting.c",
    },
    ["target-avr"] = { "src/target/avr32_ap7k.c", "src/target/avr32_jtag.c", "src/target/avr32_mem.c", "src/target/avr32_regs.c", "src/target/avrt.c" },
    ["target-mips32"] = { "src/target/mips32.c", "src/target/mips_m4k.c", "src/target/mips32_pracc.c", "src/target/mips32_dmaacc.c", "src/target/mips_ejtag.c" },
    ["target-mips64"] = { "src/target/mips64.c", "src/target/mips64_pracc.c", "src/target/mips_mips64.c" },
    ["target-nds32-core"] = { "src/target/nds32.c", "src/target/nds32_reg.c", "src/target/nds32_cmd.c", "src/target/nds32_disassembler.c", "src/target/nds32_tlb.c" },
    ["target-nds32-v3"] = { "src/target/nds32_v2.c", "src/target/nds32_v3_common.c", "src/target/nds32_v3.c", "src/target/nds32_v3m.c", "src/target/nds32_aice.c" },
    ["target-openrisc-core"] = { "src/target/openrisc/or1k.c", "src/target/openrisc/or1k_du_adv.c", "src/target/openrisc/jsp_server.c" },
    ["target-openrisc-tap"] = { "src/target/openrisc/or1k_tap_mohor.c", "src/target/openrisc/or1k_tap_vjtag.c", "src/target/openrisc/or1k_tap_xilinx_bscan.c" },
    ["target-arc"] = { "src/target/arc.c", "src/target/arc_cmd.c", "src/target/arc_jtag.c", "src/target/arc_mem.c" },
    ["target-x86-quark"] = { "src/target/quark_x10xx.c", "src/target/quark_d20xx.c", "src/target/lakemont.c", "src/target/x86_32_common.c" },
    ["target-dsp56k"] = { "src/target/dsp563xx.c", "src/target/dsp563xx_once.c", "src/target/dsp5680xx.c", "src/target/stm8.c" },
    ["target-esirisc"] = { "src/target/esirisc.c", "src/target/esirisc_jtag.c", "src/target/esirisc_trace.c" },
    ["flash-nor"] = {
        "src/flash/common.c", "src/flash/nor/core.c", "src/flash/nor/tcl.c", "src/flash/nor/drivers.c",
        "src/flash/nor/aduc702x.c", "src/flash/nor/aducm360.c", "src/flash/nor/ambiqmicro.c",
        "src/flash/nor/at91sam4.c", "src/flash/nor/at91sam4l.c", "src/flash/nor/at91samd.c",
        "src/flash/nor/at91sam3.c", "src/flash/nor/at91sam7.c", "src/flash/nor/ath79.c",
        "src/flash/nor/atsamv.c", "src/flash/nor/atsame5.c", "src/flash/nor/avrf.c",
        "src/flash/nor/bluenrg-x.c", "src/flash/nor/cc3220sf.c", "src/flash/nor/cc26xx.c",
        "src/flash/nor/cfi.c", "src/flash/nor/dsp5680xx_flash.c", "src/flash/nor/efm32.c",
        "src/flash/nor/em357.c", "src/flash/nor/esirisc_flash.c", "src/flash/nor/faux.c",
        "src/flash/nor/fespi.c", "src/flash/nor/fm3.c", "src/flash/nor/fm4.c",
        "src/flash/nor/jtagspi.c", "src/flash/nor/kinetis.c", "src/flash/nor/kinetis_ke.c",
        "src/flash/nor/lpc2000.c", "src/flash/nor/lpc288x.c", "src/flash/nor/lpc2900.c",
        "src/flash/nor/lpcspifi.c", "src/flash/nor/max32xxx.c", "src/flash/nor/mdr.c",
        "src/flash/nor/msp432.c", "src/flash/nor/mrvlqspi.c", "src/flash/nor/niietcm4.c",
        "src/flash/nor/non_cfi.c", "src/flash/nor/npcx.c", "src/flash/nor/nrf5.c",
        "src/flash/nor/numicro.c", "src/flash/nor/ocl.c", "src/flash/nor/pic32mx.c",
        "src/flash/nor/psoc4.c", "src/flash/nor/psoc5lp.c", "src/flash/nor/psoc6.c",
        "src/flash/nor/renesas_rpchf.c", "src/flash/nor/rp2040.c", "src/flash/nor/rsl10.c",
        "src/flash/nor/sfdp.c", "src/flash/nor/sh_qspi.c", "src/flash/nor/sim3x.c",
        "src/flash/nor/spi.c", "src/flash/nor/stmsmi.c", "src/flash/nor/stmqspi.c",
        "src/flash/nor/stellaris.c", "src/flash/nor/stm32f1x.c", "src/flash/nor/stm32f2x.c",
        "src/flash/nor/stm32lx.c", "src/flash/nor/stm32l4x.c", "src/flash/nor/stm32h7x.c",
        "src/flash/nor/str7x.c", "src/flash/nor/str9x.c", "src/flash/nor/str9xpec.c",
        "src/flash/nor/swm050.c", "src/flash/nor/tms470.c", "src/flash/nor/virtual.c",
        "src/flash/nor/w600.c", "src/flash/nor/xcf.c", "src/flash/nor/xmc1xxx.c", "src/flash/nor/xmc4xxx.c",
    },
    ["flash-nand"] = {
        "src/flash/nand/ecc.c", "src/flash/nand/ecc_kw.c", "src/flash/nand/core.c",
        "src/flash/nand/fileio.c", "src/flash/nand/tcl.c", "src/flash/nand/arm_io.c",
        "src/flash/nand/driver.c",
        "src/flash/nand/nonce.c", "src/flash/nand/davinci.c", "src/flash/nand/lpc3180.c",
        "src/flash/nand/lpc32xx.c", "src/flash/nand/mxc.c", "src/flash/nand/mx3.c",
        "src/flash/nand/orion.c", "src/flash/nand/s3c24xx.c", "src/flash/nand/s3c2410.c",
        "src/flash/nand/s3c2412.c", "src/flash/nand/s3c2440.c", "src/flash/nand/s3c2443.c",
        "src/flash/nand/s3c6400.c", "src/flash/nand/at91sam9.c", "src/flash/nand/nuc910.c",
    },
    ["rtos"] = {
        "src/rtos/rtos.c", "src/rtos/rtos_standard_stackings.c", "src/rtos/rtos_ecos_stackings.c",
        "src/rtos/rtos_chibios_stackings.c", "src/rtos/rtos_embkernel_stackings.c",
        "src/rtos/rtos_mqx_stackings.c", "src/rtos/rtos_ucos_iii_stackings.c",
        "src/rtos/rtos_riot_stackings.c", "src/rtos/FreeRTOS.c", "src/rtos/ThreadX.c",
        "src/rtos/eCos.c", "src/rtos/linux.c", "src/rtos/chibios.c", "src/rtos/chromium-ec.c",
        "src/rtos/embKernel.c", "src/rtos/mqx.c", "src/rtos/uCOS-III.c", "src/rtos/nuttx.c",
        "src/rtos/hwthread.c", "src/rtos/zephyr.c", "src/rtos/riot.c",
    },
    ["server"] = {
        "src/server/server.c", "src/server/telnet_server.c", "src/server/gdb_server.c",
        "src/server/tcl_server.c", "src/server/rtt_server.c", "src/server/ipdbg.c",
    },
}

local LINK_ATOM_ORDER = {
    { id = "ports/openocd/server",              lib = "ocd_server" },
    { id = "ports/openocd/rtos",                lib = "ocd_rtos" },
    { id = "ports/openocd/flash-nor",           lib = "ocd_flash_nor" },
    { id = "ports/openocd/flash-nand",          lib = "ocd_flash_nand" },
    { id = "ports/openocd/target-arm",          lib = "ocd_target_arm" },
    { id = "ports/openocd/target-riscv",        lib = "ocd_target_riscv" },
    { id = "ports/openocd/target-xtensa-esp",   lib = "ocd_target_xtensa_esp" },
    { id = "ports/openocd/target-avr", lib = "ocd_target_avr" },
    { id = "ports/openocd/target-mips32", lib = "ocd_target_mips32" },
    { id = "ports/openocd/target-mips64", lib = "ocd_target_mips64" },
    { id = "ports/openocd/target-nds32-core", lib = "ocd_target_nds32_core" },
    { id = "ports/openocd/target-nds32-v3", lib = "ocd_target_nds32_v3" },
    { id = "ports/openocd/target-openrisc-core", lib = "ocd_target_openrisc_core" },
    { id = "ports/openocd/target-openrisc-tap", lib = "ocd_target_openrisc_tap" },
    { id = "ports/openocd/target-arc", lib = "ocd_target_arc" },
    { id = "ports/openocd/target-x86-quark", lib = "ocd_target_x86_quark" },
    { id = "ports/openocd/target-dsp56k", lib = "ocd_target_dsp56k" },
    { id = "ports/openocd/target-esirisc", lib = "ocd_target_esirisc" },
    { id = "ports/openocd/target-core",         lib = "ocd_target_core" },
    { id = "ports/openocd/jtag-drivers",        lib = "ocd_jtag_drivers" },
    { id = "ports/openocd/jtag-core",           lib = "ocd_jtag_core" },
    { id = "ports/openocd/transport-protocols", lib = "ocd_transport_protocols" },
    { id = "ports/openocd/helper",              lib = "ocd_helper" },
    { id = "ports/openocd/libjaylink",          lib = "jaylink" },
    { id = "ports/openocd/jimtcl",              lib = "jim" },
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

-- Pure-Lua `bin2char.sh` replacement: concatenates OpenOCD startup `.tcl` files into `startup_tcl.inc`.
local function generate_startup_tcl_inc(fs, srcDir, outPath)
    local chunks = {}
    for _, rel in ipairs(STARTUP_TCL_ORDER) do
        local p = util.join(srcDir, rel)
        assert(fs.isfile(p), "openocd/config: missing " .. rel)
        chunks[#chunks + 1] = fs.read(p) or ""
    end
    local blob = table.concat(chunks)
    local out = { "/* Automatically generated in pure Lua (gcpkg ports/openocd/config) */" }
    local row = {}
    for i = 1, #blob do
        row[#row + 1] = string.format("0x%02x,", blob:byte(i))
        if #row == 16 then
            out[#out + 1] = table.concat(row)
            row = {}
        end
    end
    if #row > 0 then out[#out + 1] = table.concat(row) end
    fs.write(outPath, table.concat(out, "\n") .. "\n")
end

-- Pure-Lua `jimtcl/make-c-ext.tcl` replacement: embeds a pure `.tcl` extension into C.
local function generate_jim_tcl_ext_c(fs, tclPath, extName, outPath)
    local raw = assert(fs.read(tclPath), "openocd/jimtcl: missing " .. tclPath)
    local esc = {}
    for i = 1, #raw do
        local b = raw:byte(i)
        if b == 92 then esc[#esc + 1] = "\\\\"
        elseif b == 34 then esc[#esc + 1] = '\\"'
        elseif b == 10 then esc[#esc + 1] = "\\n\"\n\""
        elseif b == 13 then -- skip CR
        elseif b < 32 or b >= 127 then esc[#esc + 1] = string.format("\\x%02x", b)
        else esc[#esc + 1] = string.char(b) end
    end
    local code = string.format([[
/* Automatically generated in pure Lua (gcpkg ports/openocd/jimtcl) */
#include "jim.h"
int Jim_%sInit(Jim_Interp *interp)
{
    if (Jim_PackageProvide(interp, "%s", "1.0", JIM_ERRMSG))
        return JIM_ERR;
    return Jim_EvalSource(interp, "%s.tcl", 1, "%s");
}
]], extName, extName, extName, table.concat(esc))
    fs.write(outPath, code)
end

-- Pure-Lua `jimtcl/make-load-static-exts.tcl` replacement.
local function generate_jim_load_static_exts_c(fs, exts, outPath)
    local lines = {
        "/* Automatically generated in pure Lua (gcpkg ports/openocd/jimtcl) */",
        '#include "jim.h"',
        '#include "jimautoconf.h"',
        "int Jim_InitStaticExtensions(Jim_Interp *interp)",
        "{",
    }
    for _, e in ipairs(exts) do
        lines[#lines + 1] = "\textern int Jim_" .. e .. "Init(Jim_Interp *);"
    end
    for _, e in ipairs(exts) do
        lines[#lines + 1] = "\tJim_" .. e .. "Init(interp);"
    end
    lines[#lines + 1] = "\treturn JIM_OK;"
    lines[#lines + 1] = "}"
    fs.write(outPath, table.concat(lines, "\n") .. "\n")
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "0.12.0")
            atomic.check_version_range(ctx.name, ver, "0.11.0", "1.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            macros.VERSION = '"' .. ver .. '"'
            macros.PACKAGE_VERSION = '"' .. ver .. '"'
            macros.PACKAGE_STRING = '"openocd ' .. ver .. '"'

            local privDir = util.join(ctx.prefix, "share", "openocd-internal")
            local srcHdrDir = util.join(privDir, "src")
            local scriptsDst = util.join(ctx.prefix, "share", "openocd", "scripts")
            fs.mkdirs(srcHdrDir)
            fs.mkdirs(scriptsDst)
            fs.mkdirs(util.join(ctx.prefix, "include"))

            atomic.render_config_h({
                output = util.join(privDir, "config.h"),
                macros = macros,
                guard = "GCPKG_OPENOCD_CONFIG_H",
            })
            generate_startup_tcl_inc(fs, srcDir, util.join(srcHdrDir, "startup_tcl.inc"))

            local srcRoot = util.join(srcDir, "src")
            for _, rel in ipairs(fs.walk_files(srcRoot) or {}) do
                local norm = rel:gsub("\\", "/")
                if norm:match("%.h$") or norm:match("%.inc$") then
                    local dst = util.join(srcHdrDir, norm)
                    fs.mkdirs(util.dirname(dst))
                    fs.copy(util.join(srcRoot, norm), dst)
                end
            end

            local tclSrc = util.join(srcDir, "tcl")
            if fs.isdir(tclSrc) then
                fs.copy_tree(tclSrc, scriptsDst)
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "openocd_config",
                target = "OpenOCD::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { privDir, srcHdrDir },
                libdirs = {},
                libs = {},
                cmake_package = "openocd_config",
                cmake_target = "OpenOCD::config",
            }
        end,
    }
end

function M.jimtcl()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "0.12.0")

            local srcDir = recipe.acquire_source(ctx)
            local jimDir = util.join(srcDir, "jimtcl")
            local genDir = util.join(ctx.build_dir, "jim_gen")
            local pubInc = util.join(ctx.prefix, "include")
            fs.mkdirs(genDir)
            fs.mkdirs(pubInc)

            local isWin = (prof.os == "windows")
            local jimCfg = [[
#ifndef _JIM_CONFIG_H
#define _JIM_CONFIG_H
#define HAVE_LONG_LONG 1
#define JIM_UTF8 1
#define JIM_REFERENCES 1
#define JIM_VERSION 81
#endif
]]
            fs.write(util.join(genDir, "jim-config.h"), jimCfg)
            fs.write(util.join(pubInc, "jim-config.h"), jimCfg)

            local autoLines = {
                "#ifndef _JIMAUTOCONF_H",
                "#define _JIMAUTOCONF_H",
                '#define JIM_INSTALL_PREFIX "/usr/local"',
                '#define TCL_LIBRARY "/usr/local/lib/jim"',
                '#define TCL_PLATFORM_OS "' .. (isWin and "windows" or prof.os or "linux") .. '"',
                '#define TCL_PLATFORM_PLATFORM "' .. (isWin and "windows" or "unix") .. '"',
                '#define TCL_PLATFORM_PATH_SEPARATOR "' .. (isWin and ";" or ":") .. '"',
                "#define HAVE_LONG_LONG 1",
                "#define JIM_UTF8 1",
                "#define JIM_REFERENCES 1",
                "#define JIM_REGEXP 1",
                "#define JIM_ANSIC 1",
                "#define HAVE_STDINT_H 1",
                "#define HAVE_STDLIB_H 1",
                "#define HAVE_STRING_H 1",
                "#define HAVE_TIME_H 1",
                "#define HAVE_SYS_STAT_H 1",
                "#define HAVE_SYS_TYPES_H 1",
                "#define HAVE_ISATTY 1",
                "#define HAVE_STRPTIME 1",
                "#define HAVE_MKSTEMP 1",
                "#define HAVE_MKTIME 1",
                "#define HAVE_GMTIME 1",
                "#define HAVE_LOCALTIME 1",
                "#define HAVE_GETTIMEOFDAY 1",
                "#define jim_ext_aio 1",
                "#define jim_ext_array 1",
                "#define jim_ext_clock 1",
                "#define jim_ext_eventloop 1",
                "#define jim_ext_exec 1",
                "#define jim_ext_file 1",
                "#define jim_ext_history 1",
                "#define jim_ext_interp 1",
                "#define jim_ext_json 1",
                "#define jim_ext_namespace 1",
                "#define jim_ext_pack 1",
                "#define jim_ext_package 1",
                "#define jim_ext_readdir 1",
                "#define jim_ext_regexp 1",
                "#define jim_ext_tclprefix 1",
                "#define jim_ext_stdlib 1",
                "#define jim_ext_glob 1",
                "#define jim_ext_binary 1",
                "#define jim_ext_oo 1",
                "#define jim_ext_tree 1",
                "#define jim_ext_tclcompat 1",
            }
            if not isWin then
                for _, d in ipairs({
                    "#define HAVE_UNISTD_H 1", "#define HAVE_DIRENT_H 1", "#define HAVE_SYS_TIME_H 1",
                    "#define HAVE_SYS_SOCKET_H 1", "#define HAVE_NETINET_IN_H 1", "#define HAVE_ARPA_INET_H 1",
                    "#define HAVE_NETDB_H 1", "#define HAVE_SYS_WAIT_H 1", "#define HAVE_SIGNAL_H 1",
                    "#define HAVE_TERMIOS_H 1", "#define HAVE_FORK 1", "#define HAVE_PIPE 1",
                    "#define HAVE_WAITPID 1", "#define HAVE_SELECT 1", "#define HAVE_REALPATH 1",
                    "#define HAVE_LSTAT 1", "#define HAVE_SYMLINK 1", "#define HAVE_READLINK 1",
                    "#define HAVE_USLEEP 1", "#define HAVE_SLEEP 1", "#define HAVE_UMASK 1",
                    "#define HAVE_GETPID 1", "#define HAVE_EXECVPE 1", "#define HAVE_SIGACTION 1",
                    "#define HAVE_STRSIGNAL 1", "#define HAVE_FSYNC 1", "#define HAVE_FSEEKO 1",
                    "#define jim_ext_posix 1", "#define jim_ext_signal 1",
                }) do autoLines[#autoLines + 1] = d end
            else
                autoLines[#autoLines + 1] = "#define HAVE_WINDOWS_H 1"
                autoLines[#autoLines + 1] = "#define HAVE_WINSOCK2_H 1"
                autoLines[#autoLines + 1] = "#define jim_ext_win32 1"
            end
            autoLines[#autoLines + 1] = "#endif"
            local autoTxt = table.concat(autoLines, "\n") .. "\n"
            fs.write(util.join(genDir, "jimautoconf.h"), autoTxt)
            fs.write(util.join(pubInc, "jimautoconf.h"), autoTxt)

            for _, h in ipairs({ "jim.h", "jim-subcmd.h", "jim-signal.h", "jim-win32compat.h", "jim-eventloop.h", "jimregexp.h", "utf8.h" }) do
                local p = util.join(jimDir, h)
                if fs.isfile(p) then fs.copy(p, util.join(pubInc, h)) end
            end

            -- Ordered static extensions (matching `make-load-static-exts.tcl` priorities!)
            local staticExts = {
                "stdlib", "aio", "array", "clock", "eventloop", "exec", "file", "history",
                "interp", "json", "namespace", "oo", "pack", "package", "readdir", "regexp",
                "tclprefix", "tclcompat", "binary", "glob", "tree",
            }
            if not isWin then
                staticExts[#staticExts + 1] = "posix"
                staticExts[#staticExts + 1] = "signal"
            else
                staticExts[#staticExts + 1] = "win32"
            end

            local loadExtsC = util.join(genDir, "_load-static-exts.c")
            generate_jim_load_static_exts_c(fs, staticExts, loadExtsC)

            local sources = {
                loadExtsC,
                util.join(jimDir, "jim.c"),
                util.join(jimDir, "jim-subcmd.c"),
                util.join(jimDir, "jim-interactive.c"),
                util.join(jimDir, "jim-format.c"),
                util.join(jimDir, "utf8.c"),
                util.join(jimDir, "jimregexp.c"),
                util.join(jimDir, "jimiocompat.c"),
                util.join(jimDir, "jim-aio.c"),
                util.join(jimDir, "jim-array.c"),
                util.join(jimDir, "jim-clock.c"),
                util.join(jimDir, "jim-eventloop.c"),
                util.join(jimDir, "jim-exec.c"),
                util.join(jimDir, "jim-file.c"),
                util.join(jimDir, "jim-history.c"),
                util.join(jimDir, "jim-interp.c"),
                util.join(jimDir, "jim-json.c"),
                util.join(jimDir, "jim-namespace.c"),
                util.join(jimDir, "jim-pack.c"),
                util.join(jimDir, "jim-package.c"),
                util.join(jimDir, "jim-readdir.c"),
                util.join(jimDir, "jim-regexp.c"),
                util.join(jimDir, "jim-tclprefix.c"),
            }
            if not isWin then
                sources[#sources + 1] = util.join(jimDir, "jim-posix.c")
                sources[#sources + 1] = util.join(jimDir, "jim-signal.c")
            else
                sources[#sources + 1] = util.join(jimDir, "jim-win32.c")
                sources[#sources + 1] = util.join(jimDir, "jim-win32compat.c")
                sources[#sources + 1] = util.join(jimDir, "jim-nosignal.c")
            end

            for _, tclName in ipairs({ "stdlib", "glob", "binary", "oo", "tree", "tclcompat" }) do
                local outC = util.join(genDir, "_" .. tclName .. ".c")
                generate_jim_tcl_ext_c(fs, util.join(jimDir, tclName .. ".tcl"), tclName, outC)
                sources[#sources + 1] = outC
            end

            atomic.build_atomic_lib(ctx, {
                lib_name = "jim",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { genDir, jimDir },
                defines = isWin and { "_CRT_SECURE_NO_WARNINGS" } or { "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names("jim", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "openocd_jimtcl",
                target = "OpenOCD::jimtcl",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "jim" },
                cmake_package = "openocd_jimtcl",
                cmake_target = "OpenOCD::jimtcl",
            }
        end,
    }
end

function M.libjaylink()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = "0.3.1"

            local usbDep = assert(ctx.dep("sys-ports/libusb/libusb-1.0"), "missing sys-ports/libusb/libusb-1.0")
            local srcDir = recipe.acquire_source(ctx)
            local jlRoot = util.join(srcDir, "src", "jtag", "drivers", "libjaylink")
            local jlSrc = util.join(jlRoot, "libjaylink")
            local genDir = util.join(ctx.build_dir, "jaylink_gen")
            local genSub = util.join(genDir, "libjaylink")
            local pubInc = util.join(ctx.prefix, "include", "libjaylink")
            fs.mkdirs(genSub)
            fs.mkdirs(pubInc)

            local verH = [[
#ifndef LIBJAYLINK_VERSION_H
#define LIBJAYLINK_VERSION_H
#define JAYLINK_VERSION_PACKAGE_MAJOR 0
#define JAYLINK_VERSION_PACKAGE_MINOR 3
#define JAYLINK_VERSION_PACKAGE_MICRO 1
#define JAYLINK_VERSION_PACKAGE_STRING "0.3.1"
#define JAYLINK_VERSION_LIBRARY_CURRENT 0
#define JAYLINK_VERSION_LIBRARY_REVISION 0
#define JAYLINK_VERSION_LIBRARY_AGE 0
#define JAYLINK_VERSION_LIBRARY_STRING "0:0:0"
#endif
]]
            fs.write(util.join(genSub, "version.h"), verH)
            fs.write(util.join(pubInc, "version.h"), verH)
            fs.copy(util.join(jlSrc, "libjaylink.h"), util.join(pubInc, "libjaylink.h"))
            fs.write(util.join(genDir, "config.h"), string.format([[
#ifndef GCPKG_LIBJAYLINK_CONFIG_H
#define GCPKG_LIBJAYLINK_CONFIG_H
#define HAVE_LIBUSB 1
#define PACKAGE_VERSION "%s"
#endif
]], ver))

            local rels = {
                "buffer.c", "core.c", "c2.c", "device.c", "discovery.c", "discovery_tcp.c",
                "discovery_usb.c", "emucom.c", "error.c", "fileio.c", "jtag.c", "list.c",
                "log.c", "socket.c", "spi.c", "strutil.c", "swd.c", "swo.c", "target.c",
                "transport.c", "transport_tcp.c", "transport_usb.c", "util.c", "version.c",
            }
            local sources = {}
            for _, r in ipairs(rels) do
                local p = util.join(jlSrc, r)
                assert(fs.isfile(p), "openocd/libjaylink: missing " .. r)
                sources[#sources + 1] = p
            end

            local incDirs = { genDir, genSub, jlRoot, jlSrc }
            for _, d in ipairs(usbDep.includes or { util.join(usbDep.prefix, "include"), util.join(usbDep.prefix, "include", "libusb-1.0") }) do
                incDirs[#incDirs + 1] = d
            end

            atomic.build_atomic_lib(ctx, {
                lib_name = "jaylink",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = incDirs,
                defines = { "HAVE_CONFIG_H", "HAVE_LIBUSB=1" },
            })
            local names = atomic.shared_lib_names("jaylink", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "openocd_libjaylink",
                target = "OpenOCD::libjaylink",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { util.join(ctx.prefix, "include"), pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "jaylink" },
                cmake_package = "openocd_libjaylink",
                cmake_target = "OpenOCD::libjaylink",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "openocd/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "0.12.0")

            local cfgDep = assert(ctx.dep("ports/openocd/config"), "missing ports/openocd/config")
            local jimDep = assert(ctx.dep("ports/openocd/jimtcl"), "missing ports/openocd/jimtcl")
            local srcDir = recipe.acquire_source(ctx)

            local rels = assert(ATOM_SOURCES[spec.atom_name], "unknown openocd atom: " .. spec.atom_name)
            local sources = {}
            for _, r in ipairs(rels) do
                if not (prof.os == "windows" and r == "src/jtag/drivers/buspirate.c") then
                    local p = util.join(srcDir, r)
                    assert(fs.isfile(p), "openocd/" .. spec.atom_name .. ": missing " .. r)
                    sources[#sources + 1] = p
                end
            end

            local privDir = util.join(cfgDep.prefix, "share", "openocd-internal")
            local srcHdrDir = util.join(privDir, "src")
            local finalPref = (ctx.final_prefix or ctx.logical_prefix or "/usr/local"):gsub("\\", "/")
            local incDirs = {
                privDir,
                srcHdrDir,
                util.join(srcDir, "src"),
                util.join(srcDir, "src", "jtag", "drivers"),
                util.join(jimDep.prefix, "include"),
            }
            for _, depId in ipairs(spec.extra_inc_deps or {}) do
                local dm = assert(ctx.dep(depId), "openocd/" .. spec.atom_name .. ": missing " .. depId)
                for _, d in ipairs(dm.includes or { util.join(dm.prefix, "include") }) do
                    incDirs[#incDirs + 1] = d
                end
            end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = incDirs,
                defines = {
                    "HAVE_CONFIG_H",
                    'PKGDATADIR="' .. finalPref .. '/share/openocd"',
                    'BINPREFIX="' .. finalPref .. '/bin"',
                    'RELSTR=""',
                    'GITVERSION=""',
                    'PKGBLDDATE="reproducible"',
                },
            })
            local names = atomic.shared_lib_names(spec.lib_name, ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, srcHdrDir },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "0.12.0")

            local cfgDep = assert(ctx.dep("ports/openocd/config"), "missing ports/openocd/config")
            local jimDep = assert(ctx.dep("ports/openocd/jimtcl"), "missing ports/openocd/jimtcl")
            local usbDep = assert(ctx.dep("sys-ports/libusb/libusb-1.0"), "missing sys-ports/libusb/libusb-1.0")
            local srcDir = recipe.acquire_source(ctx)

            local mainSources = {
                util.join(srcDir, "src", "main.c"),
                util.join(srcDir, "src", "openocd.c"),
                util.join(srcDir, "src", "hello.c"),
            }
            for _, p in ipairs(mainSources) do
                assert(fs.isfile(p), "openocd/cli: missing " .. p)
            end

            local linkLibs, depKeys = {}, {}
            local isMac = (prof.os == "macos" or prof.os == "darwin")
            local useGroup = (not isMac) and (prof.os ~= "windows")
            if useGroup then linkLibs[#linkLibs + 1] = "-Wl,--start-group" end
            for _, a in ipairs(LINK_ATOM_ORDER) do
                local dm = assert(ctx.dep(a.id), "openocd/cli: missing atom " .. a.id)
                linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }),
                    "openocd/cli: missing static archive for " .. a.id)
            end
            if useGroup then linkLibs[#linkLibs + 1] = "-Wl,--end-group" end

            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(usbDep, { "usb-1.0", "libusb-1.0" }),
                "openocd/cli: missing libusb-1.0 library")
            if usbDep.key then depKeys[#depKeys + 1] = usbDep.key end

            if prof.os == "windows" then
                linkLibs[#linkLibs + 1] = "ws2_32"
                linkLibs[#linkLibs + 1] = "setupapi"
                linkLibs[#linkLibs + 1] = "ole32"
                linkLibs[#linkLibs + 1] = "advapi32"
            elseif isMac then
                linkLibs[#linkLibs + 1] = "m"
                linkLibs[#linkLibs + 1] = "pthread"
                linkLibs[#linkLibs + 1] = "objc"
                linkLibs[#linkLibs + 1] = "-framework IOKit"
                linkLibs[#linkLibs + 1] = "-framework CoreFoundation"
                linkLibs[#linkLibs + 1] = "-framework Security"
            else
                linkLibs[#linkLibs + 1] = "m"
                linkLibs[#linkLibs + 1] = "pthread"
                linkLibs[#linkLibs + 1] = "dl"
            end

            local privDir = util.join(cfgDep.prefix, "share", "openocd-internal")
            local srcHdrDir = util.join(privDir, "src")
            local finalPref = (ctx.final_prefix or ctx.logical_prefix or "/usr/local"):gsub("\\", "/")
            atomic.build_atomic_exe(ctx, {
                exe_name = "openocd",
                version = ver,
                sources = mainSources,
                include_dirs = { privDir, srcHdrDir, util.join(srcDir, "src"), util.join(jimDep.prefix, "include") },
                defines = {
                    "HAVE_CONFIG_H",
                    'PKGDATADIR="' .. finalPref .. '/share/openocd"',
                    'BINPREFIX="' .. finalPref .. '/bin"',
                    'RELSTR=""',
                    'GITVERSION=""',
                    'PKGBLDDATE="reproducible"',
                },
                link_libs = linkLibs,
                dep_keys = depKeys,
            })

            local scriptsSrc = util.join(cfgDep.prefix, "share", "openocd", "scripts")
            if fs.isdir(scriptsSrc) then
                fs.copy_tree(scriptsSrc, util.join(ctx.prefix, "share", "openocd", "scripts"))
            end
            local ext = (prof.os == "windows") and ".exe" or ""
            local binDir = util.join(ctx.prefix, "bin")
            return {
                binaries = { binDir },
                bin_map = { openocd = util.join(binDir, "openocd" .. ext) },
                exports_link_artifacts = false,
            }
        end,
    }
end

M._internals = {
    ATOM_SOURCES = ATOM_SOURCES,
    LINK_ATOM_ORDER = LINK_ATOM_ORDER,
    STARTUP_TCL_ORDER = STARTUP_TCL_ORDER,
    generate_startup_tcl_inc = generate_startup_tcl_inc,
    generate_jim_tcl_ext_c = generate_jim_tcl_ext_c,
    generate_jim_load_static_exts_c = generate_jim_load_static_exts_c,
}

return M
