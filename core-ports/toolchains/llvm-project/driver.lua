-- Toolchain driver plugin: Clang / LLVM + LLD (`core-ports/toolchains/llvm-project/driver.lua`)
--
-- Owns ALL Clang/LLVM/LLD discovery, version-pair matching, linker resolution,
-- `-fuse-ld=...` / `-march=...` / `-O*` / `-fPIC` / `-std=...` / `-stdlib=...`
-- driver flags, `llvm-*` bintool mapping, `.clangd` IDE config generation,
-- ELF `.comment` signatures, runtime search dirs, and `gcpkg llvm` CLI.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local paths = require("gcpkg.paths")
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
    name = _dmeta.name or "clang",
    abi_family = _dmeta.abi_family or "clang",
    aliases = _dmeta.aliases or {},
    default_cc = _dmeta.default_cc or "clang",
    default_cxx = _dmeta.default_cxx or "clang++",
    reject_implicit = _dmeta.reject_implicit or {},
    stdlib_support = _dmeta.stdlib_support or {},
    stdlib_aliases = _dmeta.stdlib_aliases or {},
    config_keys = _dmeta.config_keys or {},
    path_config_keys = _dmeta.path_config_keys or {},
    doctor_tools = _dmeta.doctor_tools or {},
    elf_comment_signatures = _dmeta.elf_comment_signatures or {},
    compile_flag_spec = {
        compile_only = list_to_set(_flagSpecRaw.compile_only),
        preprocess = list_to_set(_flagSpecRaw.preprocess),
        output = list_to_set(_flagSpecRaw.output),
    },
}

local function basename(p)
    return tostring(p or ""):match("([^/\\]+)$") or tostring(p or "")
end

local function getenv(k)
    return gcpkg.sys.getenv(k) or ""
end

local function path_sep_pat()
    return (gcpkg.sys.os() == "windows") and "[^;]+" or "[^:]+"
end

local function exe_suffix()
    return (gcpkg.sys.os() == "windows") and ".exe" or ""
end

local function has_bin(dir, name)
    local p = util.join(dir, name)
    if fs.isfile(p) then return p end
    local suf = exe_suffix()
    if suf ~= "" then
        local pe = util.join(dir, name .. suf)
        if fs.isfile(pe) then return pe end
    end
    return nil
end

function M.matches(binary)
    local b = basename(binary):lower():gsub("%.exe$", "")
    return b:find("clang", 1, true) ~= nil
end

function M.default_binary(kind)
    return (kind == "cxx") and "clang++" or "clang"
end

function M.platform_defaults(platform)
    return {
        platform = platform,
        cc = util.deepcopy(_dmeta.platform_cc or { "clang", "clang-cl" }),
        cxx = util.deepcopy(_dmeta.platform_cxx or { "clang++", "clang-cpp", "clang-cl" }),
        ld = util.deepcopy(_dmeta.platform_ld or { "ld.lld", "lld" }),
        reject = util.deepcopy(M.reject_implicit),
        versioned = true,
    }
end

function M.validate_config(key, val)
    if key == "llvm_home" then
        if not fs.isdir(val) then
            error("LLVM home does not exist: " .. tostring(val))
        end
        return true
    end
    return true
end

function M.llvm_home(tc)
    return tc.option("llvm_home", _dmeta.home_env_vars or { "GCPKG_LLVM_HOME", "LLVM_HOME", "LLVM_ROOT" })
end

function M.llvm_roots(tc)
    if tc.cache and tc.cache.llvm_roots then return tc.cache.llvm_roots end
    local out, seen = {}, {}
    local function add(root)
        if type(root) == "string" and root ~= "" and not seen[root] then
            seen[root] = true
            out[#out + 1] = root
        end
    end
    add(M.llvm_home(tc))

    local osName = gcpkg.sys.os()
    local scanned = {}
    if osName == "windows" then
        local winCands = util.deepcopy(_dmeta.windows_roots or {})
        if getenv("ProgramFiles") ~= "" then
            winCands[#winCands + 1] = util.join(getenv("ProgramFiles"), "LLVM")
        end
        for _, cand in ipairs(winCands) do
            if cand and has_bin(util.join(cand, "bin"), "clang") then
                add(cand)
            end
        end
    else
        local probeBases = util.deepcopy(_dmeta.unix_probe_bases or { "/usr/lib", "/usr/local", "/opt" })
        if osName == "darwin" then
            for _, d in ipairs(_dmeta.darwin_probe_bases or {}) do
                probeBases[#probeBases + 1] = d
            end
        end
        for _, base in ipairs(probeBases) do
            local ok, entries = pcall(fs.listdir, base)
            if ok and type(entries) == "table" then
                for _, entry in ipairs(entries) do
                    local lower = tostring(entry):lower()
                    if lower:match("^llvm[@%-]?(%d*)$") then
                        local root = util.join(base, entry)
                        local binDir = util.join(root, "bin")
                        if has_bin(binDir, "clang") or has_bin(binDir, "clang++") then
                            local version = tonumber(lower:match("^llvm[@%-]?(%d+)$")) or 0
                            scanned[#scanned + 1] = { root = root, version = version }
                        end
                    end
                end
            end
        end
    end
    table.sort(scanned, function(a, b)
        if a.version ~= b.version then return a.version > b.version end
        return a.root < b.root
    end)
    for _, item in ipairs(scanned) do add(item.root) end
    if tc.cache then tc.cache.llvm_roots = out end
    return out
end

function M.llvm_dirs(tc)
    local out = {}
    for _, root in ipairs(M.llvm_roots(tc)) do
        out[#out + 1] = util.join(root, "bin")
    end
    return out
end

M.tool_dirs = M.llvm_dirs

function M.runtime_search_dirs(tc)
    local out = {}
    for _, root in ipairs(M.llvm_roots(tc)) do
        out[#out + 1] = util.join(root, "lib")
    end
    return out
end

local function scan_clang(extraDirs)
    local dirs, seenDir = {}, {}
    local function addDir(dir)
        if dir and dir ~= "" and not seenDir[dir] then
            seenDir[dir] = true
            dirs[#dirs + 1] = dir
        end
    end
    for _, d in ipairs(extraDirs or {}) do addDir(d) end
    local pathEnv = getenv("PATH")
    if pathEnv == "" then pathEnv = "/usr/bin:/bin" end
    for d in pathEnv:gmatch(path_sep_pat()) do addDir(d) end

    local cc, cxx, cxxRank = {}, {}, {}
    local function setCxx(v, full, rank)
        if cxx[v] == nil or (cxxRank[v] or 0) < rank then
            cxx[v] = full
            cxxRank[v] = rank
        end
    end
    local function record(entry, dir)
        local name = tostring(entry):lower():gsub("%.exe$", "")
        if name:sub(1, 5) ~= "clang" then return end
        local v, cxxRankVal
        if name == "clang" then
            v = 0
        elseif name:match("^clang%-(%d+)$") then
            v = tonumber(name:match("^clang%-(%d+)$"))
        elseif name == "clang-cl" then
            v = 0; cxxRankVal = 1
        elseif name:match("^clang%-cl%-(%d+)$") then
            v = tonumber(name:match("^clang%-cl%-(%d+)$")); cxxRankVal = 1
        elseif name == "clang-cpp" then
            v = 0; cxxRankVal = 2
        elseif name:match("^clang%-cpp%-(%d+)$") then
            v = tonumber(name:match("^clang%-cpp%-(%d+)$")); cxxRankVal = 2
        elseif name == "clang++" then
            v = 0; cxxRankVal = 3
        elseif name:match("^clang%+%+%-(%d+)$") then
            v = tonumber(name:match("^clang%+%+%-(%d+)$")); cxxRankVal = 3
        else
            return
        end
        local full = util.join(dir, entry)
        if not fs.isfile(full) then return end
        if cxxRankVal then
            setCxx(v, full, cxxRankVal)
            if name == "clang-cl" or name:match("^clang%-cl%-(%d+)$") then
                if cc[v] == nil then cc[v] = full end
            end
            return
        end
        if v ~= nil and cc[v] == nil then cc[v] = full end
    end

    local isLinux = (gcpkg.sys.os() == "linux")
    for _, dir in ipairs(dirs) do
        if not (isLinux and dir:match("^/mnt/[a-zA-Z]/")) then
            local ok, entries = pcall(fs.listdir, dir)
            if ok and type(entries) == "table" then
                for _, entry in ipairs(entries) do record(entry, dir) end
            end
        end
    end
    if next(cc) == nil and next(cxx) == nil and isLinux then
        for _, dir in ipairs(dirs) do
            if dir:match("^/mnt/[a-zA-Z]/") then
                local ok, entries = pcall(fs.listdir, dir)
                if ok and type(entries) == "table" then
                    for _, entry in ipairs(entries) do record(entry, dir) end
                end
            end
        end
    end
    return cc, cxx
end

function M.resolve_compiler(kind, tc)
    if not tc.cache.clang_scanned_cc then
        tc.cache.clang_scanned_cc, tc.cache.clang_scanned_cxx = scan_clang(M.llvm_dirs(tc))
    end
    local cc, cxx = tc.cache.clang_scanned_cc, tc.cache.clang_scanned_cxx
    local ccVersions, cxxVersions = util.keys(cc), util.keys(cxx)
    table.sort(ccVersions, function(a, b) return a > b end)
    table.sort(cxxVersions, function(a, b) return a > b end)
    for _, v in ipairs(ccVersions) do
        if cxx[v] then
            local source = v > 0 and ("clang-" .. tostring(v)) or "clang"
            return (kind == "cxx") and cxx[v] or cc[v], source
        end
    end
    local candidate = (kind == "cxx") and
                      (cxx[cxxVersions[1]] or cxx[0]) or
                      (cc[ccVersions[1]] or cc[0])
    if candidate then
        if not tc.cache.mismatchWarn and gcpkg.log and gcpkg.log.warn then
            gcpkg.log.warn("  versioned clang pair mismatch; using " .. candidate)
            tc.cache.mismatchWarn = true
        end
        return candidate, "clang (version mismatch)"
    end
    return nil
end

function M.missing_compiler_hint(kind)
    return "no clang compiler found for " .. tostring(kind) ..
           " (looked for clang[-N] / clang++[-N] in PATH, $GCPKG_LLVM_HOME/bin " ..
           "and detected LLVM roots).\n" ..
           "  Install LLVM or set --cc/--cxx, GCPKG_CC/GCPKG_CXX, compiler.cc/cxx in " ..
           "gcpkg.yaml, or use `gcpkg llvm use DIR`.\n" ..
           "  GCPKG_ALLOW_GCC_FALLBACK=1 opts in to the gcc driver plugin explicitly."
end

function M.resolve_linker(tc, ccPath)
    local okStore, storeRoot = pcall(function() return paths.store_root() end)
    if okStore and storeRoot and storeRoot ~= "" then
        local pkgDir = util.join(storeRoot, "pkg")
        if fs.isdir(pkgDir) then
            local entries = fs.listdir(pkgDir) or {}
            table.sort(entries, function(a, b) return a > b end)
            for _, entry in ipairs(entries) do
                if entry:match("^lld%-") or entry == "lld" or
                   entry:match("^llvm%-") or entry == "llvm" or
                   entry:match("__lld%-") or entry:match("llvm%-project") then
                    for _, b in ipairs({ "ld.lld", "lld" }) do
                        local cand = has_bin(util.join(pkgDir, entry, "bin"), b)
                        if cand then return cand, "store:" .. entry end
                    end
                end
            end
        end
    end

    if type(ccPath) == "string" and (ccPath:find("/") or ccPath:find("\\", 1, true)) then
        local sib = has_bin(util.dirname(ccPath), "ld.lld")
        if sib then return sib, "lld" end
    end
    for _, dir in ipairs(M.llvm_dirs(tc)) do
        local cand = has_bin(dir, "ld.lld")
        if cand then return cand, "lld" end
    end

    local bestVer, bestPath = -1, nil
    local pathEnv = getenv("PATH")
    if pathEnv == "" then pathEnv = "/usr/bin:/bin" end
    local isLinux = (gcpkg.sys.os() == "linux")
    for dir in pathEnv:gmatch(path_sep_pat()) do
        if not (isLinux and dir:match("^/mnt/[a-zA-Z]/")) then
            local ok, entries = pcall(fs.listdir, dir)
            if ok and type(entries) == "table" then
                for _, entry in ipairs(entries) do
                    local name = tostring(entry):lower():gsub("%.exe$", "")
                    if name == "ld.lld" then
                        local full = util.join(dir, entry)
                        if fs.isfile(full) and bestVer < 0 then
                            bestVer, bestPath = 0, full
                        end
                    elseif name:match("^ld%.lld%-(%d+)$") then
                        local v = tonumber(name:match("^ld%.lld%-(%d+)$")) or 0
                        local full = util.join(dir, entry)
                        if fs.isfile(full) and v > bestVer then
                            bestVer, bestPath = v, full
                        end
                    end
                end
            end
        end
    end
    if bestPath then
        local src = bestVer > 0 and ("lld-" .. tostring(bestVer)) or "lld"
        return bestPath, src
    end
    return nil
end

function M.linker_flags(ld, ldSrc, ccPath)
    if not ld or ld == "" or ldSrc == "fallback:ld" then return {} end
    local base = basename(ld):lower():gsub("%.exe$", "")
    if base == "ld" or base == "ld.bfd" or base == "bfd" then
        return ldSrc == "configured" and { "-fuse-ld=bfd" } or {}
    end
    if base == "lld" or base == "ld.lld" or base:match("^ld%.lld%-(%d+)$") then
        if type(ccPath) == "string" and util.dirname(ccPath) == util.dirname(ld) and base == "ld.lld" then
            return { "-fuse-ld=lld" }
        end
        if ld:find("/") or ld:find("\\", 1, true) then
            return { "-fuse-ld=" .. ld }
        end
        return { "-fuse-ld=lld" }
    end
    return { "-fuse-ld=" .. ld }
end

function M.bintool(name, ccPath, tc)
    local llvmTool = "llvm-" .. tostring(name)
    if type(ccPath) == "string" and (ccPath:find("/") or ccPath:find("\\", 1, true)) then
        local cand = has_bin(util.dirname(ccPath), llvmTool)
        if cand then return cand end
    end
    for _, dir in ipairs(M.llvm_dirs(tc)) do
        local cand = has_bin(dir, llvmTool)
        if cand then return cand end
    end
    if tc.path_has_program(llvmTool) then return llvmTool end
    return nil
end

function M.isa_flag(isa, arch)
    if not isa or isa == "" then return nil end
    local norm = tostring(isa):lower()
    if norm == "native" then return "-march=native" end
    if norm == "x86-64-v1" or norm == "baseline" then
        if arch == "x86_64" or arch == "amd64" then return "-march=x86-64" end
        return nil
    end
    if norm == "armv8-a" or norm == "armv8.2-a" or norm:match("^x86%-64%-v[234]$") or norm:match("^rv64") then
        return "-march=" .. norm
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
    if tc.is_cross() then
        out[#out + 1] = "--target=" .. tc.target()
        local sysroot = tc.sysroot()
        if sysroot then out[#out + 1] = "--sysroot=" .. sysroot end
    end
    local isaFlag = M.isa_flag(prof.isa, prof.arch)
    if isaFlag then out[#out + 1] = isaFlag end
    return out
end

function M.cxx_abi_flags(tc, prof)
    local out = {}
    if prof.cxx_stdlib == "libc++" then
        out[#out + 1] = "-stdlib=libc++"
    elseif prof.cxx_stdlib == "libstdc++" and prof.cxx11_abi == 0 then
        out[#out + 1] = "-D_GLIBCXX_USE_CXX11_ABI=0"
    end
    return out
end

function M.abi_link_flags(tc, prof)
    if prof.cxx_stdlib == "libc++" then
        return { "-stdlib=libc++" }
    end
    return {}
end

function M.extra_env(tc)
    local home = M.llvm_home(tc)
    if home then return { GCPKG_LLVM_HOME = home } end
    return {}
end

function M.fingerprint_parts(tc)
    local home = M.llvm_home(tc)
    return { "llvm=" .. (home or "") }
end

function M.describe_lines(tc)
    local home = M.llvm_home(tc)
    local roots = M.llvm_roots(tc)
    local shown = {}
    for i = 1, math.min(3, #roots) do shown[#shown + 1] = roots[i] end
    return {
        "  llvm home           : " .. (home or roots[1] or "(none)") ..
            (home and " [configured]" or " [auto]"),
        "  llvm roots          : " .. (#shown > 0 and table.concat(shown, ", ") or "(none)"),
    }
end

function M.compdb_provider(tc)
    local okPort, port = pcall(require, "gcpkg.port")
    local roots = (okPort and port and port.get_roots and port.get_roots()) or {}
    if #roots == 0 then
        local share = gcpkg and gcpkg.sys and gcpkg.sys.share and gcpkg.sys.share() or nil
        if share and share ~= "" then
            roots = { util.join(share, "core-ports"), util.join(share, "ports") }
        end
    end
    for _, r in ipairs(roots) do
        local p = util.join(r, "toolchains", "llvm-project", "compdb.lua")
        if fs.isfile(p) then
            local prev = _G.GCPKG_PORT_DIR
            _G.GCPKG_PORT_DIR = util.dirname(p)
            local ok, mod = pcall(gcpkg.sys.loadchunk, p)
            _G.GCPKG_PORT_DIR = prev
            if ok and type(mod) == "table" then return mod end
        end
    end
    return nil
end

function M.write_ide_config(project_dir, includes, extra_flags)
    local prov = M.compdb_provider()
    if prov and type(prov.write_ide_config) == "function" then
        return prov.write_ide_config(project_dir, includes, extra_flags)
    end
    return nil
end

function M.cli(o, cfg, tc)
    local log = require("gcpkg.log")
    local config = require("gcpkg.config")
    local action = o.positional[2] or "show"
    local version = o.llvm_version or o.toolchain_version or o.positional[3] or ""
    local installer = "wget https://apt.llvm.org/llvm.sh && chmod +x llvm.sh && " ..
                      "sudo ./llvm.sh " .. (version ~= "" and version or "<version>")
    if action == "show" then
        local roots = M.llvm_roots(tc) or {}
        local shown = {}
        for i = 1, math.min(5, #roots) do shown[#shown + 1] = roots[i] end
        local home = M.llvm_home(tc)
        log.step("LLVM binary toolchain (no source build):")
        log.info("  platform          : " .. tc.normalize_platform() .. " (WSL == linux)")
        log.info("  selected home     : " .. (home or roots[1] or "(none)"))
        log.info("  config            : " .. config.path())
        if #shown > 0 then
            for _, root in ipairs(shown) do
                log.info("  detected          : " .. root)
            end
        else
            log.info("  detected          : (none)")
        end
        log.info("  official installer: " .. installer)
        log.info("  select after install: gcpkg llvm use /usr/lib/llvm-<version>")
        log.info("  external port     : gcpkg install llvm")
        return 0
    elseif action == "use" then
        local path = o.positional[3]
        if not path then error("gcpkg llvm use needs a directory") end
        local absolute = config.set_toolchain_value("llvm_home", path)
        log.step("LLVM home set to " .. absolute)
        log.info("  config: " .. config.path())
        log.info("  next  : gcpkg toolchain / gcpkg install llvm")
        return 0
    elseif action == "unset" then
        config.unset_toolchain_value("llvm_home")
        log.step("LLVM home selection removed")
        return 0
    elseif action == "install" then
        local script = util.join(cfg.share or gcpkg.sys.share(), "tools", "llvm-install.sh")
        log.step("LLVM official binary installer (no source build):")
        log.info("  " .. installer)
        log.info("  script: " .. script)
        if o.dry_run then
            log.info("  dry run: not executing " .. script)
            return 0
        end
        if tc.normalize_platform() == "windows" then
            log.warn("  native Windows: install LLVM binaries, then `gcpkg llvm use <dir>`")
            return 0
        end
        if not fs.isfile(script) then error("missing installer helper: " .. script) end
        local argv = { script }
        if version ~= "" then argv[#argv + 1] = version end
        gcpkg.exec(argv)
        return 0
    end
    error("unknown llvm action '" .. tostring(action) .. "' (expected show|use|unset|install)")
end

function M.compile_shared_plugin(opts, tc)
    local exec = require("gcpkg.exec")
    local lang = opts.lang == "cxx" and "cxx" or "cc"
    local compiler = opts.compiler or tc.compiler(lang)
    local cmd = { compiler, "-shared", "-fPIC", "-O2" }
    for _, def in ipairs(opts.defines or {}) do cmd[#cmd + 1] = "-D" .. def end
    for _, inc in ipairs(opts.includes or {}) do cmd[#cmd + 1] = "-I" .. inc end
    for _, fl in ipairs(opts.cflags or {}) do cmd[#cmd + 1] = fl end
    for _, src in ipairs(opts.sources or {}) do cmd[#cmd + 1] = src end
    for _, obj in ipairs(opts.objects or {}) do cmd[#cmd + 1] = obj end
    cmd[#cmd + 1] = "-o"
    cmd[#cmd + 1] = opts.output
    for _, ld in ipairs(opts.libdirs or {}) do cmd[#cmd + 1] = "-L" .. ld end
    for _, rp in ipairs(opts.rpaths or {}) do cmd[#cmd + 1] = "-Wl,-rpath," .. rp end
    for _, fl in ipairs(opts.ldflags or {}) do cmd[#cmd + 1] = fl end
    for _, lib in ipairs(opts.libs or {}) do
        if lib:sub(1, 1) == "-" or lib:find("/", 1, true) then
            cmd[#cmd + 1] = lib
        else
            cmd[#cmd + 1] = "-l" .. lib
        end
    end
    exec.run(cmd, { log = opts.log, quiet = opts.quiet ~= false, toolchain = false })
    return opts.output
end

return M
