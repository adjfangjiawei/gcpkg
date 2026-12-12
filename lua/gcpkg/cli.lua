local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local fs = require("gcpkg.fs")
local features = require("gcpkg.features")
local workspace = require("gcpkg.workspace")
local proxy = require("gcpkg.proxy")
local config = require("gcpkg.config")
local managed = require("gcpkg.managed")
local meta = require("gcpkg.meta")
local toolchain = require("gcpkg.toolchain")
local optionsMod = require("gcpkg.options")
local versionMod = require("gcpkg.version")
local M = {}

local USAGE = [[
gcpkg ]] .. (gcpkg.version or "") .. [[ -- Lua-described meta package manager

Project workflow (pnpm-style):
  gcpkg new DIR [--name=NAME]       scaffold a project (gcpkg.lua + gcpkg.yaml + gcpkg-ports/)
  gcpkg init [DIR]                  same, in the current directory
  gcpkg add DEP[@VERSION]...        add libraries to THIS project's gcpkg.yaml
  gcpkg add --local NAME            add a project-private port (gcpkg-ports/NAME/)
  gcpkg add -g DEP[@VERSION]...     add to the user-wide (public) dependency list
  gcpkg remove NAME...              remove libraries from this project
  gcpkg set PORT:KEY=VAL...         persist per-package build options in gcpkg.yaml
  gcpkg list [DIR]                  show project deps, scopes, versions and lock
  gcpkg versions PORT               list versions & dynamic URL template for a port
  gcpkg info PORT                   show port metadata, options, features & versions
  gcpkg search QUERY                search ports by name, description or build kind
  gcpkg proxy [URL|--unset]         show / set / clear the proxy configuration
  gcpkg proxy --check               verify the configured proxy listener
  gcpkg store show                show the effective package store
  gcpkg store set DIR              persist a user-wide store directory
  gcpkg store unset                remove the persisted store directory

Build / inspection:
  gcpkg build [PROJECT_DIR]         build a project + merged compile_commands.json
  gcpkg install [PORT@VERSION]     with no argument: install ALL project deps
  gcpkg compdb [PROJECT_DIR]        rebuild merged compile_commands.json only
  gcpkg inject [DIR] [--install]    write vcpkg-style toolchain/env injection
  gcpkg features PORT               list a library's YAML features
  gcpkg backends | channels         list registered install-channel ports & bootstrap adapters
  gcpkg systems                     list registered build-system plugin ports & bootstrap primitives
  gcpkg externals                   list vendor SDK ports + the env var each needs
  gcpkg ports                       list ports grouped by dependency layer
  gcpkg graph PORT                  print the bottom-up build order for a port
  gcpkg check                       validate all ports (files + dependencies)
  gcpkg doctor                      show toolchain / paths / wrapper status
  gcpkg toolchain                   show selected compilers + cross settings
  gcpkg llvm show|use DIR|unset|install [VERSION]
                                    LLVM binary toolchain (no source build)
  gcpkg port new NAME               scaffold build.lua + features.yaml

Managed workspaces (outer gcpkg / inner CMake, GN, Meson, Conan, Makefile):
  gcpkg workspace new DIR [--name=NAME]
  gcpkg workspace add --name=NAME (--url=URL|--path=PATH) [--ref=REF]
                       [--commit=SHA] [--submodules=recursive]
                       [--system=conan,cmake] [--depends=a,b] [--packages=zlib]
  gcpkg workspace remove NAME
  gcpkg workspace list | graph | status
  gcpkg workspace sync [--update] [--force]   clone/fetch/checkout/submodules
  gcpkg workspace update                     fetch latest + refresh pins
  gcpkg workspace pin NAME [SHA] [--unpin]
  gcpkg workspace build [--only=NAME] [--system=...] [--cmd=...] [--dry-run]
  gcpkg workspace inject [NAME]              injection files only, no inner build
  gcpkg workspace submodule status|sync|pin|add [REPO] [--repo=NAME]
  gcpkg sync | status | tree [-C DIR]         short aliases for a workspace

Options:
  -C DIR, --dir=DIR                operate on a project/workspace in another directory
  --name=NAME                      (new/add) project or repo name
  -g, --global                     (add/remove/proxy) user-wide config
  --local                          (add/proxy) project-specific config
  --proxy=URL                      one-shot proxy (http/https/socks5, user:pass@host)
  --no-proxy                       force a direct connection for this run
  --noproxy=LIST                   comma-separated hosts that bypass the proxy
  --check                          (proxy) check the effective proxy listener
  --store=DIR                      package store (default $GCPKG_STORE,
                                   $GCPKG_HOME, user config, or ~/.gcpkg)
  --ports=DIR[:DIR...]             public port registry roots
  --share=DIR                      engine root (contains lua/ and ports/)
  --cc=CMD, --cxx=CMD              explicit C/C++ compilers (highest priority)
  --ld=CMD, --linker=CMD           explicit linker (default #1 priority: lld, fallback: ld)
  --target=TRIPLE, --triple=TRIPLE cross target (e.g. aarch64-linux-gnu)
  --sysroot=DIR                    target sysroot
  --cross-prefix=PREFIX            cross binutils prefix (default TRIPLE-)
  --llvm-home=DIR                  select an installed LLVM/Clang binary tree
  --llvm-version=N                 version for `gcpkg llvm install`
  --feature=PORT:NAME, -f ...      enable a feature (prefix '-' disables it)
  --option=PORT:KEY=VAL, -o ...    override any package option (defines.*, shared, build_type, args, version, url, ...)
  --strict-versions                reject versions not explicitly listed in features.yaml
  -j N, --jobs=N                   parallel jobs (default: all CPU cores)
  --no-cache                       force rebuild even if the store is fresh
  --verbose                        print every executed command
  -h, --help                       this help

Managed-workspace / injection options:
  --url=URL, --path=PATH          git remote or local checkout for `workspace add`
  --ref=REF, --commit=SHA         branch/tag and optional pinned commit
  --submodules=recursive          recursive git submodule sync (or normal/shallow)
  --system=SYSTEMS                 inner build system(s), comma-separated (port-registered; see `gcpkg systems`)
  --depends=LIST, --packages=LIST  repository edges and catalog dependencies
  --cmd=COMMAND                    override an inner command; @conan@ / @canon@ etc. expand
  --only=NAME                      build/inject one repository (+ its dependencies)
  --repo=NAME                      target repo for `workspace submodule`
  --out=DIR                        injection output directory
  --install                        (inject) install dependencies before injection
  --install-prefix=DIR, --build-dir=DIR, --compdb=FILE
  --workspace-root=DIR, --project-name=NAME
  --update, --force, --unpin, --dry-run, --git-commit
  --sha=SHA, --message=MSG         (submodule add) pin + optional commit message

Examples:
  gcpkg new apps/demo && gcpkg add zlib@1.2.13 -C apps/demo
  gcpkg new apps/other && gcpkg add zlib@1.3.1 -C apps/other
  gcpkg versions zlib
  gcpkg store set ~/.cache/gcpkg-store
  gcpkg build apps/demo
  gcpkg install openssl --feature=openssl:shared
  gcpkg graph udisks2                       # feature-conditional deps
  gcpkg compdb . --ports ./ports:~/my-ports
  gcpkg workspace new ws && gcpkg workspace add -C ws --name=app --url=... --system=conan,cmake
  gcpkg workspace sync -C ws && gcpkg workspace build -C ws
  gcpkg inject apps/demo --install --system=cmake
  gcpkg build apps/demo --system=conan,cmake
  gcpkg toolchain
  gcpkg llvm show
  gcpkg llvm install 23 --dry-run
  gcpkg llvm use /usr/lib/llvm-23
  gcpkg build apps/demo --target=aarch64-linux-gnu --sysroot=/srv/sysroot
]]

local function flag_val(arg, prefix)
    if util.startswith(arg, prefix) then
        return arg:sub(#prefix + 1)
    end
    return nil
end

local function parse(args)
    local o = {
        requests = {}, options = {}, providers = {}, jobs = gcpkg.sys.nproc(), no_cache = false,
        help = false, positional = {},
    }
    local i = 1
    while i <= #args do
        local a = args[i]
        local function nextval()
            i = i + 1
            if not args[i] then
                error("missing value for " .. a)
            end
            return args[i]
        end
        local v
        if a == "-h" or a == "--help" then
            o.help = true
        elseif a == "--verbose" or a == "-v" then
            o.verbose = true
        elseif a == "--no-cache" then
            o.no_cache = true
        elseif flag_val(a, "--provider=") then
            local kv = flag_val(a, "--provider=")
            local pk, pv = kv:match("^([^=]+)=(.+)$")
            if pk then o.providers[pk] = optionsMod.parse_provider(pk, pv) end
        elseif a == "--provider" then
            local kv = nextval()
            local pk, pv = kv:match("^([^=]+)=(.+)$")
            if pk then o.providers[pk] = optionsMod.parse_provider(pk, pv) end
        elseif flag_val(a, "--triplet=") then
            o.triplet = flag_val(a, "--triplet=")
        elseif a == "--triplet" then
            o.triplet = nextval()
        elseif flag_val(a, "--proxy=") then
            o.proxy = flag_val(a, "--proxy=")
        elseif a == "--proxy" then
            o.proxy = nextval()
        elseif a == "--no-proxy" then
            o.no_proxy = true
        elseif flag_val(a, "--noproxy=") then
            o.no_proxy_list = flag_val(a, "--noproxy=")
        elseif a == "--noproxy" then
            o.no_proxy_list = nextval()
        elseif a == "--local" then
            o.local_port = true
        elseif a == "--global" or a == "-g" then
            o.global = true
        elseif flag_val(a, "--store=") then
            o.store = flag_val(a, "--store=")
        elseif a == "--store" then
            o.store = nextval()
        elseif flag_val(a, "--cc=") then
            o.cc = flag_val(a, "--cc=")
        elseif a == "--cc" then
            o.cc = nextval()
        elseif flag_val(a, "--cxx=") then
            o.cxx = flag_val(a, "--cxx=")
        elseif a == "--cxx" then
            o.cxx = nextval()
        elseif flag_val(a, "--ld=") then
            o.ld = flag_val(a, "--ld=")
        elseif a == "--ld" then
            o.ld = nextval()
        elseif flag_val(a, "--linker=") then
            o.ld = flag_val(a, "--linker=")
        elseif a == "--linker" then
            o.ld = nextval()
        elseif flag_val(a, "--target=") then
            o.target = flag_val(a, "--target=")
        elseif a == "--target" then
            o.target = nextval()
        elseif flag_val(a, "--triple=") then
            o.triple = flag_val(a, "--triple=")
        elseif a == "--triple" then
            o.triple = nextval()
        elseif flag_val(a, "--sysroot=") then
            o.sysroot = flag_val(a, "--sysroot=")
        elseif a == "--sysroot" then
            o.sysroot = nextval()
        elseif flag_val(a, "--cross-prefix=") then
            o.cross_prefix = flag_val(a, "--cross-prefix=")
        elseif a == "--cross-prefix" then
            o.cross_prefix = nextval()
        elseif flag_val(a, "--llvm-home=") then
            o.llvm_home = flag_val(a, "--llvm-home=")
        elseif a == "--llvm-home" then
            o.llvm_home = nextval()
        elseif flag_val(a, "--llvm-version=") then
            o.llvm_version = flag_val(a, "--llvm-version=")
        elseif a == "--llvm-version" then
            o.llvm_version = nextval()
        elseif flag_val(a, "--ports=") then
            o.ports = flag_val(a, "--ports=")
        elseif a == "--ports" then
            o.ports = nextval()
        elseif flag_val(a, "--share=") then
            o.share = flag_val(a, "--share=")
        elseif a == "--share" then
            o.share = nextval()
        elseif flag_val(a, "--name=") then
            o.name = flag_val(a, "--name=")
        elseif a == "--name" then
            o.name = nextval()
        elseif flag_val(a, "--dir=") then
            o.dir = flag_val(a, "--dir=")
        elseif a == "--dir" or a == "-C" then
            o.dir = nextval()
        elseif flag_val(a, "--feature=") then
            features.add_request(o.requests, flag_val(a, "--feature="))
        elseif a == "--feature" or a == "-f" then
            features.add_request(o.requests, nextval())
        elseif flag_val(a, "--option=") then
            optionsMod.add_cli(o.options, flag_val(a, "--option="))
        elseif a == "--option" or a == "-o" then
            optionsMod.add_cli(o.options, nextval())
        elseif a == "--strict-versions" then
            o.strict_versions = true
        elseif a == "--frozen-lockfile" or a == "--locked" then
            o.frozen_lockfile = true
        elseif a == "--plan" then
            o.plan = true
        elseif flag_val(a, "--libc=") then
            o.libc = flag_val(a, "--libc=")
        elseif a == "--libc" then
            o.libc = nextval()
        elseif flag_val(a, "--libc-version=") then
            o.libc_version = flag_val(a, "--libc-version=")
        elseif a == "--libc-version" then
            o.libc_version = nextval()
        elseif flag_val(a, "--cxx-stdlib=") then
            o.cxx_stdlib = flag_val(a, "--cxx-stdlib=")
        elseif a == "--cxx-stdlib" or a == "--stdlib" then
            o.cxx_stdlib = nextval()
        elseif flag_val(a, "--stdlib=") then
            o.cxx_stdlib = flag_val(a, "--stdlib=")
        elseif flag_val(a, "--cxx11-abi=") then
            o.cxx11_abi = flag_val(a, "--cxx11-abi=")
        elseif a == "--cxx11-abi" then
            o.cxx11_abi = nextval()
        elseif flag_val(a, "--isa=") then
            o.isa = flag_val(a, "--isa=")
        elseif a == "--isa" then
            o.isa = nextval()
        elseif flag_val(a, "--gpu-arch=") then
            o.gpu_arch = flag_val(a, "--gpu-arch=")
        elseif a == "--gpu-arch" then
            o.gpu_arch = nextval()
        elseif flag_val(a, "--abi-backend=") then
            o.abi_backend = flag_val(a, "--abi-backend=")
        elseif a == "--abi-backend" then
            o.abi_backend = nextval()
        elseif flag_val(a, "--numa=") then
            o.numa = flag_val(a, "--numa=")
        elseif a == "--numa" then
            o.numa = nextval()
        elseif flag_val(a, "--git=") then
            o.git = flag_val(a, "--git=")
        elseif a == "--git" then
            o.git = nextval()
        elseif flag_val(a, "--jobs=") then
            o.jobs = tonumber(flag_val(a, "--jobs=")) or o.jobs
        elseif a == "--jobs" or a == "-j" then
            o.jobs = tonumber(nextval()) or o.jobs
        elseif a:match("^%-j%d+$") then
            o.jobs = tonumber(a:match("^%-j(%d+)$"))
        elseif flag_val(a, "--url=") then
            o.url = flag_val(a, "--url=")
        elseif a == "--url" then
            o.url = nextval()
        elseif flag_val(a, "--path=") then
            o.path = flag_val(a, "--path=")
        elseif a == "--path" then
            o.path = nextval()
        elseif flag_val(a, "--ref=") then
            o.ref = flag_val(a, "--ref=")
        elseif a == "--ref" then
            o.ref = nextval()
        elseif flag_val(a, "--commit=") then
            o.commit = flag_val(a, "--commit=")
        elseif a == "--commit" then
            o.commit = nextval()
        elseif flag_val(a, "--submodules=") then
            o.submodules = flag_val(a, "--submodules=")
        elseif a == "--submodules" then
            o.submodules = nextval()
        elseif flag_val(a, "--system=") then
            o.system = flag_val(a, "--system=")
        elseif a == "--system" then
            o.system = nextval()
        elseif flag_val(a, "--systems=") then
            o.systems = flag_val(a, "--systems=")
        elseif a == "--systems" then
            o.systems = nextval()
        elseif flag_val(a, "--depends=") then
            o.depends = flag_val(a, "--depends=")
        elseif a == "--depends" then
            o.depends = nextval()
        elseif flag_val(a, "--packages=") then
            o.packages = flag_val(a, "--packages=")
        elseif a == "--packages" then
            o.packages = nextval()
        elseif flag_val(a, "--only=") then
            o.only = flag_val(a, "--only=")
        elseif a == "--only" then
            o.only = nextval()
        elseif flag_val(a, "--repo=") then
            o.repo = flag_val(a, "--repo=")
        elseif a == "--repo" then
            o.repo = nextval()
        elseif flag_val(a, "--cmd=") then
            o.cmd = flag_val(a, "--cmd=")
        elseif a == "--cmd" then
            o.cmd = nextval()
        elseif flag_val(a, "--out=") then
            o.out = flag_val(a, "--out=")
        elseif a == "--out" then
            o.out = nextval()
        elseif flag_val(a, "--install-prefix=") then
            o.install_prefix = flag_val(a, "--install-prefix=")
        elseif a == "--install-prefix" then
            o.install_prefix = nextval()
        elseif flag_val(a, "--build-dir=") then
            o.build_dir = flag_val(a, "--build-dir=")
        elseif a == "--build-dir" then
            o.build_dir = nextval()
        elseif flag_val(a, "--compdb=") then
            o.compdb = flag_val(a, "--compdb=")
        elseif a == "--compdb" then
            o.compdb = nextval()
        elseif flag_val(a, "--workspace-root=") then
            o.workspace_root = flag_val(a, "--workspace-root=")
        elseif a == "--workspace-root" then
            o.workspace_root = nextval()
        elseif flag_val(a, "--project-name=") then
            o.project_name = flag_val(a, "--project-name=")
        elseif a == "--project-name" then
            o.project_name = nextval()
        elseif flag_val(a, "--sha=") then
            o.sha = flag_val(a, "--sha=")
        elseif a == "--sha" then
            o.sha = nextval()
        elseif flag_val(a, "--pkg=") or flag_val(a, "--pkgs=") then
            v = flag_val(a, "--pkg=") or flag_val(a, "--pkgs=")
            o.pkgs = o.pkgs or {}
            for _, tok in ipairs(util.split(v, ",")) do
                if tok ~= "" then o.pkgs[#o.pkgs + 1] = tok end
            end
        elseif a == "--pkg" or a == "--pkgs" then
            o.pkgs = o.pkgs or {}
            for _, tok in ipairs(util.split(nextval(), ",")) do
                if tok ~= "" then o.pkgs[#o.pkgs + 1] = tok end
            end
        elseif a == "--with-gcpkg" then
            o.with_gcpkg = true
        elseif a == "--with-src" then
            o.with_src = true
        elseif a == "--no-deps" then
            o.no_deps = true
        elseif a == "--no-ports" then
            o.no_ports = true
        elseif flag_val(a, "--ssh-key=") then
            o.ssh_key = flag_val(a, "--ssh-key=")
        elseif a == "--ssh-key" then
            o.ssh_key = nextval()
        elseif flag_val(a, "--message=") then
            o.message = flag_val(a, "--message=")
        elseif a == "--message" then
            o.message = nextval()
        elseif a == "--install" then
            o.install = true
        elseif a == "--update" then
            o.update = true
        elseif a == "--force" then
            o.force = true
        elseif a == "--unpin" then
            o.unpin = true
        elseif a == "--dry-run" then
            o.dry_run = true
        elseif a == "--git-commit" then
            o.git_commit = true
        else
            o.positional[#o.positional + 1] = a
        end
        i = i + 1
    end
    return o
end

local function doctor(cfg, o)
    local log = require("gcpkg.log")
    log.info("gcpkg " .. (gcpkg.version or "") .. " | " .. gcpkg.sys.os() ..
             "/" .. gcpkg.sys.arch() .. " | " .. gcpkg.sys.nproc() .. " cores")
    log.info("engine (GCPKG_SHARE): " .. gcpkg.sys.share())
    log.info("lua root            : " .. gcpkg.sys.lua_root())
    log.info("store               : " .. cfg.store.root)
    log.info("store source        : " .. (cfg.store.source or "default"))
    log.info("store config        : " .. config.path())
    log.info("proxy               : " .. proxy.summary())
    local activeProxy = proxy.active()
    local listenerOk, listenerReason = proxy.check(activeProxy)
    if listenerOk then
        log.info("proxy listener     : " .. listenerReason)
    else
        log.warn("proxy listener     : " .. listenerReason)
    end
    log.info("ports roots         : " .. table.concat(cfg.ports, " : "))
    local wrapper = gcpkg.sys.wrapper_bin()
    log.info("compiler interceptor: " .. wrapper ..
             (fs.isfile(wrapper) and " [ok]" or " [MISSING]"))
    toolchain.describe()
    for _, tool in ipairs({ "clang", "clang++", "llvm-ar", "cmake", "make",
                            "perl", "curl", "tar", "pkg-config", "ninja",
                            "meson", "git" }) do
        log.info(string.format("  %-12s %s", tool, gcpkg.have(tool) and "ok" or "missing"))
    end
    return 0
end

local function llvmCli(o, cfg)
    local log = require("gcpkg.log")
    local action = o.positional[2] or "show"
    local version = o.llvm_version or o.positional[3] or ""
    local installer = "wget https://apt.llvm.org/llvm.sh && chmod +x llvm.sh && " ..
                      "sudo ./llvm.sh " .. (version ~= "" and version or "<version>")
    if action == "show" then
        local ok, roots = pcall(toolchain.llvm_roots)
        if not ok or type(roots) ~= "table" then roots = {} end
        local shown = {}
        for i = 1, math.min(5, #roots) do shown[#shown + 1] = roots[i] end
        log.step("LLVM binary toolchain (no source build):")
        log.info("  platform          : " .. toolchain.normalize_platform() ..
                 " (WSL == linux)")
        log.info("  selected home     : " ..
                 (toolchain.llvm_home() or roots[1] or "(none)"))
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
        local script = util.join(cfg.share or gcpkg.sys.share(), "tools",
                                 "llvm-install.sh")
        log.step("LLVM official binary installer (no source build):")
        log.info("  " .. installer)
        log.info("  script: " .. script)
        if o.dry_run then
            log.info("  dry run: not executing " .. script)
            return 0
        end
        if toolchain.normalize_platform() == "windows" then
            log.warn("  native Windows: install LLVM binaries, then `gcpkg llvm use <dir>`")
            return 0
        end
        if not fs.isfile(script) then error("missing installer helper: " .. script) end
        local argv = { script }
        if version ~= "" then argv[#argv + 1] = version end
        gcpkg.exec(argv)
        return 0
    end
    error("unknown llvm action '" .. tostring(action) ..
          "' (expected show|use|unset|install)")
end

local function project_dir(o)
    if o.dir then
        return util.abs(o.dir)
    end
    local extra = o.positional[2]
    if extra and not extra:match("^%-") then
        return util.abs(extra)
    end
    return workspace.find_root(fs.cwd()) or fs.cwd()
end

local function tail(list, from)
    local out = {}
    for i = from, #list do
        out[#out + 1] = list[i]
    end
    return out
end

local function managedRoot(o)
    local start = o.dir and util.abs(o.dir) or fs.cwd()
    local root = managed.find_root(start)
    if not root then
        error("not inside a managed workspace (no workspace.yaml); run `gcpkg workspace new DIR`")
    end
    return root
end

local function workspaceCli(o, cfg)
    local log = require("gcpkg.log")
    local sub = o.positional[2]
    if not sub then error("workspace needs a subcommand (new/add/remove/list/graph/status/sync/update/pin/build/inject/submodule)") end
    local root = sub ~= "new" and managedRoot(o) or nil
    if sub == "new" then
        local dir = o.positional[3] or o.dir
        if not dir then error("workspace new needs a directory (gcpkg workspace new DIR)") end
        paths.allow_root(util.abs(dir))
        meta.init(dir, o.name)
        log.info("  add repos: gcpkg workspace add -C " .. dir .. " --name=NAME --url=URL")
        log.info("  then:      gcpkg workspace sync -C " .. dir)
        return 0
    end
    paths.allow_root(root)
    if sub == "add" then
        local name = o.name or o.positional[3]
        if not name then error("workspace add needs --name=NAME") end
        local sysStr = tostring(o.system or o.systems or ""):lower()
        local isConan = sysStr:find("conan", 1, true) ~= nil
        local isCanon = sysStr:find("canon", 1, true) ~= nil
        meta.add(root, {
            name = name, url = o.url, path = o.path, ref = o.ref,
            commit = o.commit, submodules = o.submodules,
            system = o.system or o.systems,
            depends = o.depends, packages = o.packages,
            conan_cmd = isConan and o.cmd or nil,
            canon_cmd = isCanon and o.cmd or nil,
            commands = o.commands,
        })
        return 0
    elseif sub == "remove" then
        local name = o.positional[3] or o.name
        if not name then error("workspace remove needs a repo name") end
        meta.remove(root, name)
        return 0
    elseif sub == "list" then
        return meta.list(root, cfg, o)
    elseif sub == "graph" then
        return meta.graph(root, cfg, o)
    elseif sub == "status" then
        return meta.status(root, cfg, o)
    elseif sub == "sync" or sub == "update" then
        local opts = util.merge(o, { update = (sub == "update" or o.update == true),
                                     force = o.force })
        meta.sync(root, cfg, opts)
        return 0
    elseif sub == "pin" then
        local name = o.positional[3]
        local sha = o.positional[4]
        if not name then error("workspace pin needs a repo name") end
        meta.pin(root, name, sha, { unpin = o.unpin })
        return 0
    elseif sub == "build" then
        local opts = util.merge(o, { only = o.only or o.positional[3],
                                     dry_run = o.dry_run, cmd = o.cmd })
        meta.build(root, cfg, opts)
        return 0
    elseif sub == "inject" then
        local repo = o.repo or o.only or o.positional[3]
        local opts = util.merge(o, { only = repo, repo = repo })
        meta.inject(root, cfg, opts)
        return 0
    elseif sub == "submodule" then
        local action = o.positional[3]
        local repo = o.repo or o.positional[4]
        if not action then error("workspace submodule needs status|sync|pin|add") end
        return meta.submodule(root, action, util.merge(o, { repo = repo }))
    end
    error("unknown workspace subcommand: " .. tostring(sub))
end

function M.main(args)
    local o = parse(args or gcpkg.args)
    -- R20: establish the hard write boundary BEFORE proxy.configure() or any
    -- other code can create a state file.  Exactly two roots are writable:
    -- the resolved store and the gcpkg program directory.  NO exceptions.
    -- The resolved store root is reused below so boundary and store agree.
    local relocateMod = require("gcpkg.relocate")
    local rawStoreArg = o.store or gcpkg.sys.getenv("GCPKG_STORE")
    local remoteStoreTarget = nil
    local boundaryStore, boundarySource
    if rawStoreArg and relocateMod.is_remote(rawStoreArg) then
        remoteStoreTarget = relocateMod.parse_target(rawStoreArg)
        local localStage = gcpkg.sys.getenv("GCPKG_LOCAL_STAGE_STORE")
        if localStage and localStage ~= "" then
            boundaryStore, boundarySource = util.abs(localStage), "GCPKG_LOCAL_STAGE_STORE"
        else
            local cfgLocal = config.store()
            if cfgLocal and not relocateMod.is_remote(cfgLocal) then
                boundaryStore, boundarySource = util.abs(cfgLocal), "local-stage(config)"
            else
                boundaryStore, boundarySource = util.abs(util.join(fs.cwd(), ".gcpkg", "remote-stage")), "local-stage(cwd)"
            end
        end
    else
        boundaryStore, boundarySource = config.resolve(o.store)
    end
    paths.configure(boundaryStore)
    if o.verbose then
        gcpkg.sys.set_verbose(true)
    end
    -- Resolve once per process: downloads, git clones and build hooks all
    -- read proxy.env() from this configuration.
    proxy.configure({
        proxy = o.proxy, no_proxy = o.no_proxy,
        no_proxy_list = o.no_proxy_list,
        project_dir = workspace.find_root(o.dir or fs.cwd()),
    })
    if o.help or #o.positional == 0 then
        print(USAGE)
        return 0
    end

    local port = require("gcpkg.port")
    local storeMod = require("gcpkg.store")
    local log = require("gcpkg.log")
    local cmd = o.positional[1]
    if cmd == "store" then
        local sub = o.positional[2] or "show"
        if sub == "set" then
            local path = o.positional[3]
            if not path then error("gcpkg store set needs a directory") end
            local absolute = config.set_store(path)
            log.step("global store set to " .. absolute)
            log.info("  config: " .. config.path())
            return 0
        elseif sub == "unset" then
            config.unset_store()
            log.step("global store setting removed")
            log.info("  config: " .. config.path())
            return 0
        elseif sub == "show" then
            local root, source = config.resolve(o.store)
            log.step("store: " .. root)
            log.info("  source: " .. source)
            log.info("  config: " .. config.path())
            log.info("  persistent: " .. (config.store() or "(none)"))
            return 0
        else
            error("unknown store action '" .. sub .. "' (expected show|set|unset)")
        end
    end
    local publicRoots = o.ports and util.split(o.ports, ":") or port.default_roots()
    -- Inside a project, its private ports are searched first; the user-wide
    -- registry comes before engine/public registries. Outside a project this
    -- is just the old default roots plus ~/.gcpkg/ports.  `gcpkg inject` also
    -- accepts a directory containing only gcpkg.yaml/gcpkg.lock (no gcpkg.lua).
    local projDir = workspace.find_root(o.dir or fs.cwd())
    if not projDir and (cmd == "inject" or cmd == "build" or cmd == "compdb") then
        local candidate = project_dir(o)
        if fs.isfile(util.join(candidate, "gcpkg.yaml")) or
           fs.isfile(util.join(candidate, "gcpkg.lock")) then
            projDir = candidate
        end
    end
    local py = projDir and workspace.read_yaml(util.join(projDir, "gcpkg.yaml")) or {}
    local roots = port.expand_roots(util.map(workspace.roots(projDir, publicRoots, py),
                          function(r) return util.abs(r) end))
    port.set_roots(roots)
    local storeRoot, storeSource = boundaryStore, boundarySource
    local st = storeMod.new(storeRoot)
    st.source = storeSource
    gcpkg.sys.add_root(util.join(st.root, "lua"))
    local wsRoot = managed.find_root(o.dir or fs.cwd())
    local wy = wsRoot and workspace.read_yaml(util.join(wsRoot, "workspace.yaml")) or {}
    local tripletMod = require("gcpkg.triplet")
    if o.triplet and o.triplet ~= "" then
        tripletMod.set_cli(o.triplet)
    end
    local activeTriplet = tripletMod.active({ triplet = o.triplet or py.triplet or wy.triplet })
    local tripletPreset = tripletMod.preset(activeTriplet, roots)
    local mergedProjAbi = util.merge(
        type(wy.abi) == "table" and wy.abi or {},
        type(py.abi) == "table" and py.abi or {}
    )
    toolchain.configure({
        cc = o.cc, cxx = o.cxx, ld = o.ld,
        target = o.target, triple = o.triple,
        sysroot = o.sysroot, cross_prefix = o.cross_prefix,
        llvm_home = o.llvm_home,
        libc = o.libc, libc_version = o.libc_version,
        cxx_stdlib = o.cxx_stdlib, cxx11_abi = o.cxx11_abi,
        isa = o.isa, gpu_arch = o.gpu_arch,
        abi_backend = o.abi_backend,
        triplet_preset = tripletPreset,
        triplet_cli = tripletMod.is_cli_selected(),
        project = util.merge(config.toolchain_block(wy), config.toolchain_block(py)),
        project_abi = mergedProjAbi,
        user = config.read_toolchain(),
        state_dir = st.root,
    })
    local mergedProviders = util.merge(
        config.read_providers(),
        optionsMod.providers_from_yaml(wy),
        optionsMod.providers_from_yaml(py),
        o.providers or {}
    )
    local cfg = {
        store = st, ports = roots, requests = o.requests, options = o.options,
        providers = mergedProviders,
        strict_versions = o.strict_versions,
        frozen_lockfile = o.frozen_lockfile,
        jobs = o.jobs,
        no_cache = o.no_cache, share = o.share or gcpkg.sys.share(),
        system = o.system, systems = o.systems, cmd = o.cmd,
        commands = o.commands, out = o.out, install_prefix = o.install_prefix,
        build_dir = o.build_dir, compdb = o.compdb,
        workspace_root = o.workspace_root, project_name = o.project_name,
        dry_run = o.dry_run, update = o.update, force = o.force,
    }

    if cmd == "workspace" then
        return workspaceCli(o, cfg)
    elseif cmd == "toolchain" then
        toolchain.validate()
        toolchain.describe()
        return 0
    elseif cmd == "env" then
        local hfMod = require("gcpkg.host_facts")
        local facts = hfMod.collect()
        log.step("host environment profile:")
        for line in hfMod.format_summary(facts):gmatch("[^\r\n]+") do
            log.info("  " .. line)
        end
        local prof = toolchain.abi_profile(facts)
        log.step("active ABI target:")
        log.info(string.format("  os=%s arch=%s libc=%s%s cxx_stdlib=%s cxx11_abi=%s isa=%s backend=%s",
            tostring(prof.os), tostring(prof.arch), tostring(prof.libc),
            prof.libc_version and ("@" .. prof.libc_version) or "",
            tostring(prof.cxx_stdlib), tostring(prof.cxx11_abi),
            tostring(prof.isa), tostring(prof.backend)))
        return 0
    elseif cmd == "audit" then
        local hfMod = require("gcpkg.host_facts")
        local compatMod = require("gcpkg.compat")
        local facts = hfMod.collect()
        local dir = o.positional[2] and util.abs(o.positional[2]) or projDir
        local prevTc = nil
        if dir and fs.isfile(util.join(dir, "gcpkg.yaml")) then
            local dy = workspace.read_yaml(util.join(dir, "gcpkg.yaml")) or {}
            prevTc = toolchain.with_project_abi(dy.abi, dy.toolchain)
        end
        local activeAbi = toolchain.abi_profile(facts)
        local nodes = {}
        local label = "store " .. st.root
        if dir and fs.isfile(util.join(dir, "gcpkg.lock")) then
            label = "project " .. dir
            local locked = workspace.read_lock(dir)
            for _, r in ipairs((locked and locked.resolved) or {}) do
                local m = r.key and storeMod.read_manifest(st, r.key) or nil
                nodes[#nodes + 1] = m or r
            end
        else
            for _, k in ipairs(storeMod.list_manifests(st)) do
                local m = storeMod.read_manifest(st, k)
                if m then nodes[#nodes + 1] = m end
            end
        end
        local rep = compatMod.check_graph(nodes, activeAbi, facts, { project_name = label })
        if prevTc ~= nil then toolchain.restore(prevTc) end
        if rep.ok and #(rep.warnings or {}) == 0 then
            log.step("audit OK: " .. #nodes .. " package(s) checked against " .. label)
            return 0
        end
        print(compatMod.format_report(rep, "audit " .. label))
        return rep.ok and 0 or 1
    elseif cmd == "llvm" then
        return llvmCli(o, cfg)
    elseif cmd == "provider" then
        local action = o.positional[2] or "list"
        if action == "list" or action == "show" then
            local all = config.read_providers()
            local keys = util.keys(all)
            if #keys == 0 then
                log.info("  (no default providers configured; use `gcpkg provider set <port> <spec>`)")
            else
                for _, k in ipairs(keys) do
                    local p = all[k]
                    local spec = (p.name or k) .. (p.version and ("@" .. p.version) or "")
                    if p.features and #p.features > 0 then
                        spec = spec .. "[" .. table.concat(p.features, ",") .. "]"
                    end
                    log.info(string.format("  %-22s -> %s", k, spec))
                end
            end
            return 0
        elseif action == "set" then
            local pname = o.positional[3]
            local pspec = o.positional[4]
            if not pname or not pspec then
                error("provider set needs <port> <spec> (e.g. `gcpkg provider set llvm llvm@19.1.7[source]`)")
            end
            config.set_provider(pname, pspec)
            log.step("provider set: " .. pname .. " -> " .. pspec)
            return 0
        elseif action == "unset" or action == "remove" then
            local pname = o.positional[3]
            if not pname then error("provider unset needs <port>") end
            config.set_provider(pname, nil)
            log.step("provider unset: " .. pname)
            return 0
        end
        error("unknown provider action '" .. tostring(action) .. "' (expected list|set|unset)")
    elseif cmd == "sync" or cmd == "update" then
        local mr = managedRoot(o)
        paths.allow_root(mr)
        meta.sync(mr, cfg,
                  util.merge(o, { update = (cmd == "update" or o.update == true) }))
        return 0
    elseif cmd == "status" then
        return meta.status(managedRoot(o), cfg, o)
    elseif cmd == "tree" then
        return meta.graph(managedRoot(o), cfg, o)
    elseif cmd == "inject" then
        local pdir = project_dir(o)
        paths.allow_root(pdir)
        if o.out then paths.allow_root(util.abs(o.out)) end
        if o.build_dir then paths.allow_root(util.abs(o.build_dir)) end
        if o.install_prefix then paths.allow_root(util.abs(o.install_prefix)) end
        local injection = require("gcpkg.inject").from_lock(pdir, cfg, {
            out = o.out, install = o.install, system = o.system,
            systems = o.systems, build_dir = o.build_dir,
            install_prefix = o.install_prefix, compdb = o.compdb,
            workspace_root = o.workspace_root, project_name = o.project_name,
        })
        log.step("dependency injection written to " .. injection.dir)
        for _, k in ipairs(util.keys(injection.files or {})) do
            local p = injection.files[k]
            if type(p) == "string" and p ~= "" then
                log.info(string.format("  %-18s: %s", k, p))
            end
        end
        return 0
    elseif cmd == "proxy" then
        local value = o.positional[2]
        if o.local_port and not projDir then
            error("--local needs a gcpkg project (run `gcpkg new DIR` first)")
        end
        if projDir and not o.global then
            paths.allow_root(projDir)
        end
        if value == "--check" or value == "check" then
            local p = proxy.describe({ project_dir = projDir, proxy = o.proxy,
                                       no_proxy = o.no_proxy,
                                       no_proxy_list = o.no_proxy_list })
            local ok, reason = proxy.check(p)
            if ok then
                log.step("proxy listener     : " .. reason)
                return 0
            end
            log.error("proxy listener     : " .. reason)
            return 1
        elseif value == "--unset" then
            local path = proxy.unset({ project_dir = projDir, global = o.global })
            log.step("cleared proxy from " .. path)
        elseif value and not value:match("^%-") then
            local path = proxy.set({ project_dir = projDir, global = o.global,
                                     url = value, no_proxy_list = o.no_proxy_list })
            log.step("set proxy " .. proxy.redact(value) .. " in " .. path)
        else
            proxy.describe({ project_dir = projDir, proxy = o.proxy,
                             no_proxy = o.no_proxy,
                             no_proxy_list = o.no_proxy_list })
        end
        return 0
    elseif cmd == "doctor" then
        return doctor(cfg, o)
    elseif cmd == "new" or cmd == "init" then
        local dir = o.positional[2] or (cmd == "init" and fs.cwd() or nil)
        if not dir then
            error("new needs a directory (gcpkg new DIR)")
        end
        paths.allow_root(util.abs(dir))
        local created = workspace.new_project(dir, o.name)
        log.step("created project " .. created)
        log.info("  gcpkg.lua / gcpkg.yaml / src/main.c / gcpkg-ports/")
        log.info("  next: gcpkg add zlib@1.2.13 -C " .. dir)
        return 0
    elseif cmd == "add" then
        local specs = tail(o.positional, 2)
        if #specs == 0 then
            error("add needs at least one dependency (e.g. gcpkg add zlib@1.2.13)")
        end
        if projDir and not o.global then paths.allow_root(projDir) end
        workspace.add(projDir, specs, {
            roots = roots, storeRoot = st.root, global = o.global,
            local_port = o.local_port,
            url = o.url, git = o.git, ref = o.ref, path = o.path,
            strict_versions = o.strict_versions,
        })
        return 0
    elseif cmd == "set" then
        local specs = tail(o.positional, 2)
        if #specs == 0 then
            error("set needs at least one option (e.g. gcpkg set opencv:shared=true opencv:defines.BUILD_LIST=core,dnn)")
        end
        if projDir then paths.allow_root(projDir) end
        workspace.set_options(projDir, specs, {
            roots = roots, storeRoot = st.root,
        })
        log.step("updated options in " .. util.join(projDir, "gcpkg.yaml"))
        return 0
    elseif cmd == "remove" then
        local specs = tail(o.positional, 2)
        if #specs == 0 then
            error("remove needs at least one library name")
        end
        if projDir and not o.global then paths.allow_root(projDir) end
        workspace.remove(projDir, specs, {
            roots = roots, storeRoot = st.root, global = o.global,
        })
        return 0
    elseif cmd == "list" then
        local dir = project_dir(o)
        local root = workspace.find_root(dir)
        if not root then
            error("not inside a gcpkg project: " .. dir)
        end
        workspace.list(root, { storeRoot = st.root, roots = roots })
        return 0
    elseif cmd == "versions" then
        local name = o.positional[2]
        if not name then
            error("versions needs a port name")
        end
        workspace.describe_versions(name, roots)
        return 0
    elseif cmd == "search" then
        local query = (o.positional[2] or ""):lower()
        local graph = require("gcpkg.graph")
        local ports = graph.ports(roots)
        local names = util.keys(ports)
        local hits = 0
        for _, n in ipairs(names) do
            local s = ports[n].spec or {}
            local desc = tostring(s.description or "")
            local kind = tostring(s._recipe_kind or "custom")
            if query == "" or n:lower():find(query, 1, true) or
               desc:lower():find(query, 1, true) or kind:lower():find(query, 1, true) then
                hits = hits + 1
                log.info(string.format("  %-22s %-12s %-10s %s",
                    n, tostring(s.version or "?"), "[" .. kind .. "]", desc))
            end
        end
        log.step(hits .. " port(s) matched" .. (query ~= "" and (" '" .. query .. "'") or ""))
        return 0
    elseif cmd == "info" then
        local name = o.positional[2]
        if not name then error("info needs a port name") end
        local dir, canon = port.find(name, roots)
        if not dir then error("port '" .. name .. "' not found") end
        local spec = port.load(dir)
        local fspec = port.features_file(dir) or {}
        local tmpl, tkind = versionMod.template_info(spec, fspec)
        log.step("port " .. (spec.name or canon) .. " @ " .. tostring(spec.version or "?") ..
                 (canon ~= name and (" (alias: " .. name .. ")") or ""))
        log.info("  dir         : " .. dir)
        log.info("  kind        : " .. tostring(spec._recipe_kind or "custom"))
        if spec.description then log.info("  description : " .. tostring(spec.description)) end
        if spec.license then log.info("  license     : " .. tostring(spec.license)) end
        if spec.homepage then log.info("  homepage    : " .. tostring(spec.homepage)) end
        local deps, seenDep = {}, {}
        for _, list in ipairs({ spec.dependencies or {}, fspec.dependencies or {} }) do
            for _, d in ipairs(list) do
                local ds = workspace.dep_string(d)
                if not seenDep[ds] then
                    seenDep[ds] = true
                    deps[#deps + 1] = ds
                end
            end
        end
        log.info("  deps        : " .. (#deps > 0 and table.concat(deps, ", ") or "(none)"))
        if tmpl then
            log.info("  versions    : any version via [" .. tkind .. "] " .. tmpl)
        end
        local avail = util.keys(fspec.versions or {})
        if #avail > 0 then
            log.info("  pinned      : " .. table.concat(avail, ", "))
        end
        print(features.describe(fspec.features or fspec, name))
        print(optionsMod.describe_manifest(fspec, name))
        return 0
    elseif cmd == "build" then
        local pdir = project_dir(o)
        paths.allow_root(pdir)
        require("gcpkg.project").build(pdir, cfg, {
            system = o.system, systems = o.systems, cmd = o.cmd,
            dry_run = o.dry_run,
        })
        return 0
    elseif cmd == "compdb" then
        local pdir = project_dir(o)
        paths.allow_root(pdir)
        require("gcpkg.project").build(pdir, cfg, {
            skip_build = true, system = o.system, systems = o.systems,
            cmd = o.cmd,
        })
        return 0
    elseif cmd == "install" then
        -- Triplet probing is lazy (runs on first port that requests platform
        -- facts), so remote SSH / system-channel / pure header installs never
        -- require a local C compiler just to start.
        if not o.positional[2] then
            -- pnpm-style: install every dependency of the current project.
            local root = workspace.find_root(o.dir or fs.cwd())
            if not root then
                error("install with no argument needs a gcpkg.yaml (run `gcpkg new DIR`)")
            end
            paths.allow_root(root)
            local ordered = workspace.install_project(root, cfg)
            if remoteStoreTarget and type(ordered) == "table" and #ordered > 0 then
                local keys = {}
                for _, item in ipairs(ordered) do
                    if item.key then keys[#keys + 1] = item.key end
                end
                if #keys > 0 then
                    log.step("deploying " .. #keys .. " project package(s) to remote SSH store " .. remoteStoreTarget.raw)
                    relocateMod.migrate(st.root, remoteStoreTarget.raw, {
                        pkgs = keys,
                        with_deps = not o.no_deps,
                        with_gcpkg = o.with_gcpkg,
                        with_ports = not o.no_ports,
                        with_src = o.with_src,
                        ssh_key = o.ssh_key,
                        dry_run = o.dry_run,
                    })
                end
            end
            return 0
        end
        local m = port.install_or_backend(o.positional[2], cfg)
        if m.key then
            log.info("manifest: " .. storeMod.manifest_path(st, m.key))
        end
        if remoteStoreTarget and m.key then
            log.step("deploying " .. m.key .. " (+ deps) to remote SSH store " .. remoteStoreTarget.raw)
            local rep = relocateMod.migrate(st.root, remoteStoreTarget.raw, {
                pkgs = { m.key },
                with_deps = not o.no_deps,
                with_gcpkg = o.with_gcpkg,
                with_ports = not o.no_ports,
                with_src = o.with_src,
                ssh_key = o.ssh_key,
                dry_run = o.dry_run,
            })
            for _, w in ipairs(rep.warnings) do log.warn("  " .. w) end
            for _, r in ipairs(rep.reinstall_required) do
                log.warn(string.format("  REMOTE REINSTALL REQUIRED (scope=system): %s [%s]",
                    r.key, table.concat(r.effects or {}, ", ")))
            end
            log.step(string.format("remote install complete: pushed %d store-portable package(s) to %s (%d system package(s) require host install)",
                #rep.relocated, remoteStoreTarget.raw, #rep.reinstall_required))
        end
        return 0
    elseif cmd == "triplet" then
        local triplet = require("gcpkg.triplet")
        local sub = o.positional[2] or "show"
        if sub == "list" then
            for _, n in ipairs(triplet.list()) do
                print(string.format("  %-24s %s", n, (triplet.spec(n) or {}).description or ""))
            end
        elseif sub == "use" then
            local n = o.positional[3]
            if not n then error("triplet use needs a name") end
            triplet.set_active(n)
            log.step("triplet set to " .. n .. " (config: " .. config.path() .. ")")
        elseif sub == "new" then
            local n = o.positional[3]
            if not n then error("triplet new needs a name") end
            log.step("triplet file: " .. triplet.create(n))
        else
            local n = o.positional[3] or triplet.active(o)
            triplet.ensure({ triplet = n })
            print(triplet.describe(n))
        end
        return 0
    elseif cmd == "features" then
        if not o.positional[2] then
            error("features needs a port name")
        end
        local dir = port.find(o.positional[2])
        if not dir then
            error("port '" .. o.positional[2] .. "' not found")
        end
        local spec = port.features_file(dir) or {}
        print(features.describe(spec.features or spec, o.positional[2]))
        return 0
    elseif cmd == "backends" or cmd == "channels" then
        for _, b in ipairs(require("gcpkg.backends").probe_all(roots)) do
            log.info(string.format("  %-12s %-8s %s", b.name,
                                   b.available and "ready" or "n/a", b.detail))
        end
        return 0
    elseif cmd == "systems" then
        local br = require("gcpkg.build_rules")
        for _, p in ipairs(br.ordered_plugins(roots)) do
            local kindTag = p.bootstrap and "bootstrap" or "plugin"
            local mk = (#(p.markers or {}) > 0) and (" markers=[" .. table.concat(p.markers, ",") .. "]") or ""
            log.info(string.format("  %-12s %-10s port=%s%s", p.name, kindTag, p.port, mk))
        end
        return 0
    elseif cmd == "externals" then
        -- Purely static: no download, no SDK required. Prints the exact
        -- environment variable a user must point at a locally installed SDK.
        local graph = require("gcpkg.graph")
        local ports = graph.ports(roots)
        local names = util.keys(ports)
        table.sort(names)
        local n = 0
        for _, name in ipairs(names) do
            local sdk = (ports[name].spec or {}).sdk
            if sdk then
                n = n + 1
                local set = gcpkg.sys.getenv(sdk.env or "") and "set" or "unset"
                local detail = sdk.url or sdk.description or ""
                if sdk.installer then
                    detail = detail .. " | install: " .. sdk.installer
                end
                log.info(string.format("  %-16s %-28s %-6s %s", name,
                    sdk.env or "?", set, detail))
            end
        end
        log.step(n .. " external SDK ports (point the env var at the SDK before install)")
        return 0
    elseif cmd == "ports" then
        local graph = require("gcpkg.graph")
        local ports = graph.ports(roots)
        local layers = graph.layers(ports, o.requests, roots)
        local names = util.keys(ports)
        table.sort(names, function(a, b)
            if layers[a] ~= layers[b] then
                return layers[a] < layers[b]
            end
            return a < b
        end)
        log.info(#names .. " ports (L0 = no gcpkg dependencies)")
        for _, n in ipairs(names) do
            local e = ports[n]
            local deps = {}
            for _, d in ipairs(graph.deps(e, o.requests, n)) do
                deps[#deps + 1] = graph.dep_name(d)
            end
            log.info(string.format("  L%-2d %-14s %-10s deps=[%s]%s", layers[n], n,
                (e.spec or {}).version or "?", table.concat(deps, ","),
                e.error and (" ERROR: " .. e.error) or ""))
        end
        return 0
    elseif cmd == "graph" then
        local name = o.positional[2]
        if not name then
            error("graph needs a port name")
        end
        local graph = require("gcpkg.graph")
        local ports = graph.ports(roots)
        local order = graph.order(name, ports, o.requests, o.options, roots)
        local canon = port.resolve_name(name, roots)
        log.step("bottom-up build order for " .. canon .. (canon ~= name and (" (alias: " .. name .. ")") or "") .. ":")
        for i, n in ipairs(order) do
            log.info(string.format("  %2d. %s", i, n))
        end
        return 0
    elseif cmd == "check" then
        local graph = require("gcpkg.graph")
        local ports = graph.ports(roots)
        local problems = graph.validate(ports, o.requests, roots)
        for _, p in ipairs(problems) do
            log.warn("  " .. p)
        end
        if #problems > 0 then
            log.error(#problems .. " problem(s) found")
            return 1
        end
        log.step(#util.keys(ports) .. " ports OK (build.lua + features.yaml + resolvable deps)")
        return 0
    elseif cmd == "migrate-info" then
        local filter = o.positional[2]
        local relocate = require("gcpkg.relocate")
        local keys = storeMod.list_manifests(st)
        local nStore, nSystem = 0, 0
        for _, key in ipairs(keys) do
            local m = storeMod.read_manifest(st, key)
            if m and (not filter or m.name == filter or key == filter) then
                local scope = m.scope
                local rel = m.relocation
                if not scope or not rel then
                    local info = relocate.inspect(m.prefix, {}, {})
                    scope = scope or info.scope
                    rel = rel or info.relocation
                end
                if scope == "system" then nSystem = nSystem + 1 else nStore = nStore + 1 end
                local eff = (m.system_effects and #m.system_effects > 0)
                            and (" effects=[" .. table.concat(m.system_effects, ",") .. "]") or ""
                log.info(string.format("  %-30s scope=%-6s strategy=%-14s elf=%d%s",
                    key, scope, rel.strategy or "?", tonumber(rel.elf_count or 0), eff))
            end
        end
        log.step(string.format("migration summary: %d store-portable, %d system (reinstall required)", nStore, nSystem))
        return 0
    elseif cmd == "relocate" or cmd == "migrate" then
        local srcArg = o.positional[2]
        local dstArg = o.positional[3]
        if cmd == "migrate" and not dstArg then
            -- Convenience: `gcpkg migrate <DST>` migrates from current active store
            dstArg = srcArg
            srcArg = storeRoot
        elseif cmd == "relocate" and not dstArg then
            dstArg = storeRoot
        end
        if not srcArg or srcArg == "" or not dstArg or dstArg == "" then
            error(cmd .. " needs <SRC_STORE> <DST_STORE> (supports local paths or ssh://[user@]host[:port]/path)")
        end
        local relocate = require("gcpkg.relocate")
        if o.plan then
            if relocate.is_remote(srcArg) then
                error("migrate --plan currently requires a local source store")
            end
            local srcRoot = util.abs(srcArg)
            local srcSt = {
                root = srcRoot,
                manifest = util.join(srcRoot, "manifest"),
                pkg = util.join(srcRoot, "pkg"),
            }
            local plan = relocate.plan_migration(srcSt, srcSt.root, dstArg, nil, {
                pkgs = o.pkgs,
                with_deps = not o.no_deps,
            })
            log.step(string.format("migration plan (%s -> %s):", srcSt.root, dstArg))
            log.info(string.format("  Level 0 reuse-direct   : %d package(s) (no patchelf needed)", #plan.reuse_direct))
            log.info(string.format("  Level 1 rewrite-prefix : %d package(s) (text configs only)", #plan.rewrite_prefix))
            log.info(string.format("  Level 2 patchelf       : %d package(s) (ABI compatible, surgical RPATH/INTERP)", #plan.patchelf))
            log.info(string.format("  Level 3 rebuild        : %d package(s) (incompatible ABI/ISA/driver)", #plan.rebuild))
            for _, r in ipairs(plan.rebuild) do
                local rs = {}
                for _, d in ipairs(r.reasons or {}) do
                    rs[#rs + 1] = tostring(d.code) .. "(" .. tostring(d.detail) .. ")"
                end
                log.warn(string.format("  REBUILD %s [ring=%d]: %s", r.key, tonumber(r.ring or 0), table.concat(rs, "; ")))
            end
            return 0
        end
        local rep
        if cmd == "relocate" and not relocate.is_remote(srcArg) and not relocate.is_remote(dstArg)
           and not fs.isdir(srcArg) and fs.isdir(dstArg) then
            -- Classic in-place relocation after user manually copied store from old_path -> new_path
            local dstSt = storeMod.new(util.abs(dstArg))
            paths.allow_root(dstSt.root)
            rep = relocate.relocate_store(dstSt, srcArg, dstSt.root, {
                pkgs = o.pkgs,
                with_deps = not o.no_deps,
                dry_run = o.dry_run,
            })
        else
            if not relocate.is_remote(dstArg) then
                paths.allow_root(util.abs(dstArg))
            end
            rep = relocate.migrate(srcArg, dstArg, {
                pkgs = o.pkgs,
                with_deps = not o.no_deps,
                with_gcpkg = o.with_gcpkg,
                with_ports = not o.no_ports,
                with_src = o.with_src,
                ssh_key = o.ssh_key,
                dry_run = o.dry_run,
            })
        end
        for _, w in ipairs(rep.warnings) do
            log.warn("  " .. w)
        end
        for _, r in ipairs(rep.reinstall_required) do
            local rs = {}
            for _, d in ipairs(r.reasons or {}) do
                rs[#rs + 1] = tostring(d.code) .. ": " .. tostring(d.detail)
            end
            local detail = #rs > 0 and table.concat(rs, "; ") or table.concat(r.effects or {}, ", ")
            log.warn(string.format("  REBUILD/REINSTALL REQUIRED (ring=%s): %s [%s]",
                tostring(r.ring or "system"), r.key, detail))
        end
        log.step(string.format("%s complete: %d store-portable package(s) -> %s%s; %d system package(s) require host reinstall",
            cmd, #rep.relocated, dstArg,
            rep.bundled_gcpkg and " (+ bundled gcpkg runtime)" or "",
            #rep.reinstall_required))
        return 0
    elseif cmd == "port" and o.positional[2] == "new" then
        local name = o.positional[3]
        if not name then
            error("port new needs a name")
        end
        -- Always scaffold into the FIRST PUBLIC root, not a project-private
        -- directory -- public ports are shared by every project.
        local pubRoot = util.abs(publicRoots[1])
        paths.allow_root(pubRoot)
        local dir = util.join(pubRoot, name)
        if fs.exists(util.join(dir, "build.lua")) then
            error("port already exists: " .. dir)
        end
        workspace.scaffold_port(dir, name)
        log.step("created port " .. dir)
        return 0
    end
    log.error("unknown command: " .. tostring(cmd))
    print(USAGE)
    return 1
end

return M
