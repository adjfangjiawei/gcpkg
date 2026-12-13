-- Toolchain driver plugin: Zig cc/c++ hermetic libc backend
-- (`core-ports/toolchains/zig--ziglang/driver.lua`)
--
-- Owns ALL Zig `-target` computation, libc-floor backend selection, and
-- hermetic `zig cc`/`zig c++` shim synthesis so `lua/gcpkg/toolchain.lua`,
-- `lua/gcpkg/abi.lua`, and `lua/gcpkg/port.lua` contain ZERO Zig-specific logic.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")

local _portDir = _G.GCPKG_PORT_DIR
local _dmeta = {}
if _portDir then
    local fp = util.join(_portDir, "features.yaml")
    if fs.isfile(fp) then
        local ok, parsed = pcall(yaml.parse, fs.read(fp) or "")
        if ok and type(parsed) == "table" and type(parsed.toolchain_driver) == "table" then
            _dmeta = parsed.toolchain_driver
        end
    end
end

local function list_to_set(list)
    local s = {}
    for _, v in ipairs(list or {}) do s[v] = true end
    return s
end

local _flagSpecRaw = _dmeta.compile_flag_spec or {}
local M = {
    name = _dmeta.name or "zig",
    abi_family = _dmeta.abi_family or "clang",
    supports_libc_floor = _dmeta.supports_libc_floor ~= false,
    aliases = _dmeta.aliases or {},
    default_cc = _dmeta.default_cc or "zig cc",
    default_cxx = _dmeta.default_cxx or "zig c++",
    stdlib_support = _dmeta.stdlib_support or {},
    doctor_tools = _dmeta.doctor_tools or {},
    compile_flag_spec = {
        compile_only = list_to_set(_flagSpecRaw.compile_only),
        preprocess = list_to_set(_flagSpecRaw.preprocess),
        output = list_to_set(_flagSpecRaw.output),
    },
}

local function basename(p)
    return tostring(p or ""):match("([^/\\]+)$") or tostring(p or "")
end

function M.matches(binary)
    local b = basename(binary):lower():gsub("%.exe$", ""):gsub("%.cmd$", "")
    return b == "zig" or b:match("^zig%-cc") ~= nil or b:match("^zig%-cxx") ~= nil
end

function M.default_binary(kind)
    return (kind == "cxx") and "zig c++" or "zig cc"
end

function M.zig_target(tc, prof)
    prof = prof or tc.abi_profile()
    if prof.backend ~= "zig" then return nil end
    local zArch = (_dmeta.arch_aliases or {})[prof.arch] or prof.arch
    if prof.os == "linux" then
        if prof.libc == "musl" then
            return zArch .. "-linux-musl"
        end
        local base = zArch .. "-linux-gnu"
        if prof.libc_version and prof.libc_version ~= "" then
            return base .. "." .. prof.libc_version
        end
        return base
    end
    local mappedOs = (_dmeta.os_targets or {})[prof.os]
    if mappedOs then return zArch .. "-" .. mappedOs end
    return zArch .. "-" .. tostring(prof.os)
end

-- Synthesize thin `<store>/bin/zig-cc-<target>` and `zig-cxx-<target>` shims
-- atomically so upstream build systems transparently target pinned glibc/musl.
function M.prepare_shim(tc, st, abiSurface)
    if abiSurface == "tool" then return nil end
    local zigTgt = M.zig_target(tc)
    if not zigTgt then return nil end
    local toolsMod = require("gcpkg.tools")
    local zigBin = toolsMod.resolve("zig", st.root)
    local safeTgt = zigTgt:gsub("[^%w%.%-]", "_")
    local isWin = (gcpkg.sys.os() == "windows")
    local ext = isWin and ".cmd" or ""
    local zigCc = util.join(st.bin, "zig-cc-" .. safeTgt .. ext)
    local zigCxx = util.join(st.bin, "zig-cxx-" .. safeTgt .. ext)
    local function writeExec(dst, sub)
        local tmp = dst .. ".tmp." .. tostring(math.random(100000, 999999))
        if isWin then
            fs.write(tmp, "@echo off\r\n\"" .. zigBin .. "\" " .. sub .. " -target " .. zigTgt .. " %*\r\n")
        else
            local qBin = "'" .. tostring(zigBin):gsub("'", "'\\''") .. "'"
            fs.write(tmp, "#!/bin/sh\nexec " .. qBin .. " " .. sub .. " -target " .. zigTgt .. " \"$@\"\n")
            if fs.chmod then
                fs.chmod(tmp, 493)
            else
                pcall(gcpkg.exec, { "chmod", "+x", tmp }, { quiet = true })
            end
        end
        if fs.rename then
            pcall(fs.rename, tmp, dst)
        else
            fs.copy(tmp, dst)
            pcall(fs.rm, tmp)
        end
    end
    writeExec(zigCc, "cc")
    writeExec(zigCxx, "c++")
    return { cc = zigCc, cxx = zigCxx }
end

function M.isa_flag(isa, arch)
    if not isa or isa == "" then return nil end
    local norm = tostring(isa):lower()
    if norm == "native" then return "-march=native" end
    if norm == "x86-64-v1" or norm == "baseline" then
        if arch == "x86_64" or arch == "amd64" then return "-march=x86-64" end
        return nil
    end
    return "-march=" .. norm
end

function M.build_type_flags(bt)
    local btf = _dmeta.build_type_flags or {}
    local key = tostring(bt or "Release"):lower()
    return btf[key] or btf.release or "-O2 -DNDEBUG"
end

function M.pic_flag()
    return _dmeta.pic_flag or "-fPIC"
end

function M.std_flag(lang, std)
    if not std or std == "" then return nil end
    local s = tostring(std)
    if lang == "cxx" or lang == "c++" then
        if not s:match("^%-std=") then return "-std=c++" .. s:gsub("^c%+%+", "") end
        return s
    end
    if not s:match("^%-std=") then return "-std=c" .. s:gsub("^c", "") end
    return s
end

function M.compile_flags(tc, prof)
    local out = {}
    local isaFlag = M.isa_flag(prof.isa, prof.arch)
    if isaFlag then out[#out + 1] = isaFlag end
    return out
end

function M.cxx_abi_flags(tc, prof)
    if prof.cxx_stdlib == "libc++" then
        return { "-stdlib=libc++" }
    elseif prof.cxx_stdlib == "libstdc++" and prof.cxx11_abi == 0 then
        return { "-D_GLIBCXX_USE_CXX11_ABI=0" }
    end
    return {}
end

function M.abi_link_flags(tc, prof)
    if prof.cxx_stdlib == "libc++" then
        return { "-stdlib=libc++" }
    end
    return {}
end

function M.linker_flags()
    -- Zig cc/c++ uses its bundled LLD automatically.
    return {}
end

function M.extra_env(tc)
    local zt = M.zig_target(tc)
    if zt then return { GCPKG_ZIG_TARGET = zt } end
    return {}
end

function M.compile_shared_plugin(opts, tc)
    local exec = require("gcpkg.exec")
    local lang = opts.lang == "cxx" and "cxx" or "cc"
    local compiler = opts.compiler or tc.compiler(lang)
    local cmd = { compiler, "-shared", "-fPIC", "-O2" }
    for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "-I" .. inc end
    for _, fl in ipairs(opts.cflags or {}) do cmd[#cmd + 1] = fl end
    for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = src end
    cmd[#cmd + 1] = "-o"
    cmd[#cmd + 1] = opts.output
    for _, fl in ipairs(opts.ldflags or {}) do cmd[#cmd + 1] = fl end
    exec.run(cmd, { log = opts.log, quiet = opts.quiet ~= false, toolchain = false })
    return opts.output
end

return M
