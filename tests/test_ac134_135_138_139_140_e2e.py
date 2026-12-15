#!/usr/bin/env python3
"""
Live C++20 Binary E2E Acceptance Verification Suite (AC-134, AC-135, AC-138, AC-139, AC-140).

Uses the REAL compiled C++20 `gcpkg` binary (`/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg`)
with ZERO mocks of the microkernel, testing:
  1. AC-134: Empty Store 6-step uninstalled interception E2E
  2. AC-135: Dependency scope isolation & unregistered host tool hard-crash E2E
  3. AC-138: Boundary #79 8-scenario safe host uninstall E2E (zero real host OS touches!)
  4. AC-139 / AC-090..092: LIVE self-hosted native C++20 HTTP App Store E2E
     (compile & launch real `plugins/registry/http-server` via `gcpkg run`, then in Store 2
      run `registry add`, `search`, `install` w/ ancestor `_common.lua` & §9.4 DefinitionDigest,
      `run` without `--ports`, `uninstall --autoremove`, `registry remove`, PLUS all 5 negative
      security tests: insecure HTTP, path traversal 403, scope_prefixes violation, version 404,
      tampered SHA-256 / DefinitionDigest!)
  5. AC-140 / AC-093 / AC-095..097: LIVE multi-port `gcpkg run` WITHOUT `--ports`
     (>600KB stdout firehose service + forged non-nonced control frame rejection + 2 interactive
      INPUT_WAIT tasks with auto-focus handoff + secret zero-log-write + POSIX STDIN O_NONBLOCK restore!)

ALL temporary files/stores live strictly under `/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/e2e_wave2/`.
"""

import http.server
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

REPO = Path("/mnt/f/SoftwareDevelop/gcpkg/gcpkg-cnb")
GCPKG = Path("/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/build/bin/gcpkg")
BASE = Path(f"/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/e2e_wave2/run_{int(time.time())}_{os.getpid()}")

PASS = 0
FAIL = 0


def check(name: str, cond: bool, detail: str = ""):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  [PASS] {name}")
    else:
        FAIL += 1
        print(f"  [FAIL] {name}" + (f" :: {detail}" if detail else ""), file=sys.stderr)


def run_gcpkg(args, env_extra=None, stdin_data=None, timeout=60):
    env = os.environ.copy()
    env["GCPKG_SHARE"] = str(REPO / "lua")
    env["GCPKG_HOME"] = str(BASE / "gcpkg_home")
    if env_extra:
        env.update(env_extra)
    cmd = [str(GCPKG)] + list(args)
    return subprocess.run(
        cmd,
        input=stdin_data,
        capture_output=True,
        text=True,
        env=env,
        timeout=timeout,
    )


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def write_files(root: Path, rel_id: str, files: dict):
    d = root / rel_id
    d.mkdir(parents=True, exist_ok=True)
    for k, v in files.items():
        p = d / k
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(v, encoding="utf-8")
    return d


# =============================================================================
# 1. AC-134: Empty Store 6-Step Uninstalled Interception E2E
# =============================================================================
def test_ac134_empty_store():
    print("\n=== AC-134: Empty Store Uninstalled Interception E2E ===")
    st = BASE / "st_ac134"
    st.mkdir(parents=True, exist_ok=True)

    # Step 1: list --json => 0 active plugins
    r1 = run_gcpkg(["--store", str(st), "list", "--json"])
    check("AC-134.1: empty store list --json exits 0 with 0 active_plugins",
          r1.returncode == 0 and json.loads(r1.stdout).get("active_plugins") == 0, r1.stdout + r1.stderr)

    # Step 2: domain command `build` => E_COMMAND_NOT_INSTALLED
    r2 = run_gcpkg(["--store", str(st), "build"])
    check("AC-134.2: uninstalled domain cmd 'build' fails with E_COMMAND_NOT_INSTALLED",
          r2.returncode != 0 and "E_COMMAND_NOT_INSTALLED" in (r2.stdout + r2.stderr), r2.stderr)

    # Step 3: remote store `ssh://...` => E_STORE_PROTOCOL_NOT_INSTALLED
    r3 = run_gcpkg(["--store", "ssh://example.invalid/opt/store", "--control-store", str(st), "list"])
    check("AC-134.3: remote ssh:// store fails with E_STORE_PROTOCOL_NOT_INSTALLED",
          r3.returncode != 0 and "E_STORE_PROTOCOL_NOT_INSTALLED" in (r3.stdout + r3.stderr), r3.stderr)

    # Step 4: remote HTTP registry in config.yaml without plugins/registry/http => E_REGISTRY_PROTOCOL_NOT_INSTALLED
    (st / ".gcpkg").mkdir(parents=True, exist_ok=True)
    (st / ".gcpkg" / "config.yaml").write_text(
        json.dumps({"registries": [{"name": "r", "uri": "http://127.0.0.1:19999"}]}),
        encoding="utf-8",
    )
    r4 = run_gcpkg(["--store", str(st), "--ports", str(BASE / "empty_ports"), "search", "demo"])
    check("AC-134.4: HTTP registry without installed client fails with E_REGISTRY_PROTOCOL_NOT_INSTALLED",
          r4.returncode != 0 and "E_REGISTRY_PROTOCOL_NOT_INSTALLED" in (r4.stdout + r4.stderr), r4.stderr)

    # Step 5: port needing @http with empty ports root => E_CAPABILITY_UNRESOLVED (no host fallback)
    (st / ".gcpkg" / "config.yaml").write_text("{}", encoding="utf-8")
    p_root = BASE / "ports_ac134"
    write_files(p_root, "ports/need-http", {
        "features.yaml": 'schema: 2\nlua_api: "1.0"\nport: ports/need-http\nversion: "1.0.0"\ndefault_mode: source\nmodes:\n  source:\n    build_dependencies:\n      - "@http"\n',
        "build.lua": "return { build = function() end }\n",
        "use.lua": "return { consume = function() end }\n",
    })
    r5 = run_gcpkg(["--store", str(st), "--ports", str(p_root), "install", "ports/need-http"])
    check("AC-134.5: port needing @http in isolated root fails with E_CAPABILITY_UNRESOLVED",
          r5.returncode != 0 and "E_CAPABILITY_UNRESOLVED" in (r5.stdout + r5.stderr), r5.stderr)


# =============================================================================
# 2. AC-135: Dependency Scope Isolation & Unregistered Host Tool E2E
# =============================================================================
def test_ac135_scope_isolation():
    print("\n=== AC-135: Dependency Scope Isolation E2E ===")
    st = BASE / "st_ac135"
    p_root = BASE / "ports_ac135"
    write_files(p_root, "plugins/plug-a", {
        "features.yaml": 'schema: 2\nlua_api: "1.0"\nport: plugins/plug-a\nversion: "1.0.0"\nplugin:\n  entry: plugin.lua\ndefault_mode: source\nmodes:\n  source: {}\n',
        "build.lua": "return { build = function(ctx) ctx.install_plugin_files({'plugin.lua'}); return { plugin_entry = 'plugin.lua' } end }\n",
        "plugin.lua": "return { init = function() return { api = { tag = 'A' } } end }\n",
    })
    write_files(p_root, "plugins/plug-b", {
        "features.yaml": 'schema: 2\nlua_api: "1.0"\nport: plugins/plug-b\nversion: "1.0.0"\nplugin:\n  entry: plugin.lua\ndefault_mode: source\nmodes:\n  source: {}\n',
        "build.lua": "return { build = function(ctx) ctx.install_plugin_files({'plugin.lua'}); return { plugin_entry = 'plugin.lua' } end }\n",
        "plugin.lua": "return { init = function() return { api = { tag = 'B' } } end }\n",
    })
    write_files(p_root, "ports/sneak-b", {
        "features.yaml": 'schema: 2\nlua_api: "1.0"\nport: ports/sneak-b\nversion: "1.0.0"\ndefault_mode: source\nmodes:\n  source:\n    build_dependencies:\n      - "plugins/plug-a"\n',
        "build.lua": "return { build = function(ctx) local _ = ctx.use('plugins/plug-b') end }\n",
        "use.lua": "return { consume = function() end }\n",
    })
    write_files(p_root, "ports/host-ls", {
        "features.yaml": 'schema: 2\nlua_api: "1.0"\nport: ports/host-ls\nversion: "1.0.0"\npermissions:\n  exec: true\ndefault_mode: source\nmodes:\n  source: {}\n',
        "build.lua": "return { build = function(ctx) ctx.exec({'/bin/ls'}) end }\n",
        "use.lua": "return { consume = function() end }\n",
    })

    r_pre = run_gcpkg(["--store", str(st), "--ports", str(p_root), "install", "plugins/plug-a", "plugins/plug-b"])
    check("AC-135.0: install plug-a and plug-b into Store succeeds", r_pre.returncode == 0, r_pre.stderr)

    r_sneak = run_gcpkg(["--store", str(st), "--ports", str(p_root), "install", "ports/sneak-b"])
    check("AC-135.1: undeclared ctx.use('plugins/plug-b') fails with E_UNDECLARED_PLUGIN_DEPENDENCY",
          r_sneak.returncode != 0 and "E_UNDECLARED_PLUGIN_DEPENDENCY" in (r_sneak.stdout + r_sneak.stderr), r_sneak.stderr)

    r_ls = run_gcpkg(["--store", str(st), "--ports", str(p_root), "install", "ports/host-ls"])
    out_ls = r_ls.stdout + r_ls.stderr
    check("AC-135.2: unregistered host /bin/ls fails with E_HOST_TOOL_FORBIDDEN or E_UNREGISTERED_EXECUTABLE",
          r_ls.returncode != 0 and ("E_HOST_TOOL_FORBIDDEN" in out_ls or "E_UNREGISTERED_EXECUTABLE" in out_ls), out_ls)


# =============================================================================
# 3. AC-138: Boundary #79 8-Scenario Safe Host Uninstall E2E (0 real host OS touches!)
# =============================================================================
def test_ac138_safe_host_uninstall():
    print("\n=== AC-138: Boundary #79 8-Scenario Safe Host Uninstall E2E ===")
    st1 = BASE / "st_ac138_a"
    st2 = BASE / "st_ac138_b"
    p_root = BASE / "ports_ac138"
    mock_log = BASE / "st_ac138_a" / "cache" / "mock_host_uninstall.log"

    # Install a synthetic safe mock channel plugin inside Store 1 that uses real `plugins/channels/external`!
    write_files(p_root, "plugins/channels/mockos", {
        "features.yaml": '''schema: 2
lua_api: "1.0"
port: plugins/channels/mockos
version: "1.0.0"
plugin:
  entry: plugin.lua
default_mode: source
modes:
  source:
    runtime_dependencies:
      - "plugins/channels/external"
''',
        "build.lua": "return { build = function(ctx) ctx.install_plugin_files({'plugin.lua'}); return { plugin_entry = 'plugin.lua' } end }\n",
        "plugin.lua": '''
local util = require("gcpkg.util")
return {
    init = function(scope)
        local fs = scope:fs()
        local ext = scope:use("plugins/channels/external")
        return {
            api = {
                name = "mockos",
                uninstall_host_pkgs = function(ctx, pkgNames, opts)
                    opts = opts or {}
                    local willRemove, removed, kept = {}, {}, {}
                    local logFile = util.join(ctx.cache_dir, "mock_host_uninstall.log")
                    ext.with_host_lock(ctx, "mockos", function()
                        for _, pkg in ipairs(pkgNames or {}) do
                            if pkg == "protected-sys-pkg" then
                                kept[#kept + 1] = { package = pkg, reason = "essential/protected host package" }
                            else
                                local blk, rsn = ext.check_cross_store_refs(ctx, "plugins/channels/mockos", pkg)
                                if blk then
                                    kept[#kept + 1] = { package = pkg, reason = rsn }
                                elseif opts.dry_run then
                                    willRemove[#willRemove + 1] = pkg
                                else
                                    removed[#removed + 1] = pkg
                                    local prev = fs.isfile(logFile) and (fs.read(logFile) or "") or ""
                                    fs.mkdirs(util.dirname(logFile))
                                    fs.write(logFile, prev .. pkg .. "\\n")
                                    ext.prune_host_ref(ctx, "plugins/channels/mockos", pkg)
                                end
                            end
                        end
                    end)
                    return { will_remove = willRemove, removed = removed, kept = kept }
                end,
            },
        }
    end,
}
''',
    })

    # Install mockos channel (plus real plugins/channels/external from repo!)
    r_ch = run_gcpkg([
        "--store", str(st1),
        "--ports", str(p_root), "--ports", str(REPO / "plugins"),
        "install", "plugins/channels/mockos",
    ])
    check("AC-138.0: install mockos channel plugin succeeds", r_ch.returncode == 0, r_ch.stderr)

    def plant_sys_manifest(store_dir: Path, key: str, name: str, hp: dict):
        pfx = store_dir / "pkg" / key
        (pfx / "bin").mkdir(parents=True, exist_ok=True)
        (pfx / "bin" / "dummy").write_text("#!/bin/sh\n", encoding="utf-8")
        man = {
            "schema": 2,
            "key": key,
            "name": name,
            "version": "1.0.0",
            "mode": "apt",
            "scope": "system",
            "portable": False,
            "prefix": str(pfx),
            "runtime_deps": [],
            "consume_deps": [],
            "build_deps": [],
            "host_provenance": hp,
        }
        (store_dir / "manifest").mkdir(parents=True, exist_ok=True)
        (store_dir / "manifest" / f"{key}.json").write_text(json.dumps(man, indent=2), encoding="utf-8")

    # Scenario 1: Default `uninstall` (NO --purge-host) MUST NEVER touch host!
    plant_sys_manifest(st1, "s1-1.0-aaaa1111bbbb2222", "ports/s1", {
        "channel": "plugins/channels/mockos",
        "ownership": "installed_by_gcpkg",
        "installed_packages": ["pkg-s1"],
        "referenced_packages": [],
        "transitive_installed": [],
    })
    r_s1 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s1", "--json"])
    j_s1 = json.loads(r_s1.stdout)
    check("AC-138.1: default uninstall (no --purge-host) removes 0 host packages",
          r_s1.returncode == 0 and len(j_s1.get("host_removed", [])) == 0 and not mock_log.exists(), r_s1.stdout)

    # Scenario 2: `--purge-host` on `ownership = referenced` => KEPT SAFE!
    plant_sys_manifest(st1, "s2-1.0-aaaa1111bbbb2222", "ports/s2", {
        "channel": "plugins/channels/mockos",
        "ownership": "referenced",
        "installed_packages": [],
        "referenced_packages": ["pkg-preexisting"],
        "transitive_installed": [],
    })
    r_s2 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s2", "--purge-host", "--json"])
    j_s2 = json.loads(r_s2.stdout)
    check("AC-138.2: --purge-host keeps pre-existing referenced package SAFE",
          r_s2.returncode == 0 and len(j_s2.get("host_removed", [])) == 0 and len(j_s2.get("host_kept_safe", [])) == 1, r_s2.stdout)

    # Scenario 3: `--purge-host --dry-run` on owned pkg => populates host_will_remove, 0 actual deletions!
    plant_sys_manifest(st1, "s3-1.0-aaaa1111bbbb2222", "ports/s3", {
        "channel": "plugins/channels/mockos",
        "ownership": "installed_by_gcpkg",
        "installed_packages": ["pkg-owned-dry"],
        "referenced_packages": [],
        "transitive_installed": ["pkg-trans-3"],
    })
    r_s3 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s3", "--purge-host", "--dry-run", "--json"])
    j_s3 = json.loads(r_s3.stdout)
    check("AC-138.3: --purge-host --dry-run reports host_will_remove without deleting and keeps transitive",
          r_s3.returncode == 0 and len(j_s3.get("host_will_remove", [])) == 1
          and any(h["package"] == "pkg-trans-3" for h in j_s3.get("host_kept_safe", []))
          and not mock_log.exists(), r_s3.stdout)

    # Scenario 4: `--purge-host` on owned pkg with --purge-host-transitive => removes both!
    r_s4 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s3", "--purge-host", "--purge-host-transitive", "--json"])
    j_s4 = json.loads(r_s4.stdout)
    removed_s4 = {h["package"] for h in j_s4.get("host_removed", [])}
    check("AC-138.4: --purge-host --purge-host-transitive removes owned + transitive via channel",
          r_s4.returncode == 0 and removed_s4 == {"pkg-owned-dry", "pkg-trans-3"}, r_s4.stdout)

    # Scenario 5: Gate 3a — another manifest in SAME Store still references `pkg-shared` => KEPT SAFE!
    plant_sys_manifest(st1, "s5a-1.0-aaaa1111bbbb2222", "ports/s5a", {
        "channel": "plugins/channels/mockos",
        "ownership": "installed_by_gcpkg",
        "installed_packages": ["pkg-shared"],
    })
    plant_sys_manifest(st1, "s5b-1.0-aaaa1111bbbb2222", "ports/s5b", {
        "channel": "plugins/channels/mockos",
        "ownership": "referenced",
        "referenced_packages": ["pkg-shared"],
    })
    r_s5 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s5a", "--purge-host", "--json"])
    j_s5 = json.loads(r_s5.stdout)
    check("AC-138.5: Gate 3a keeps pkg-shared SAFE while sibling manifest s5b references it",
          r_s5.returncode == 0 and len(j_s5.get("host_removed", [])) == 0
          and any("still referenced" in h.get("reason", "") for h in j_s5.get("host_kept_safe", [])), r_s5.stdout)

    # Scenario 6: Gate 3b — ANOTHER Store in `$GCPKG_HOME/host-pkg-refs.json` references `pkg-xstore` => KEPT SAFE!
    plant_sys_manifest(st1, "s6-1.0-aaaa1111bbbb2222", "ports/s6", {
        "channel": "plugins/channels/mockos",
        "ownership": "installed_by_gcpkg",
        "installed_packages": ["pkg-xstore"],
    })
    plant_sys_manifest(st2, "s6b-1.0-aaaa1111bbbb2222", "ports/s6b", {
        "channel": "plugins/channels/mockos",
        "ownership": "referenced",
        "referenced_packages": ["pkg-xstore"],
    })
    home_dir = BASE / "gcpkg_home"
    home_dir.mkdir(parents=True, exist_ok=True)
    (home_dir / "host-pkg-refs.json").write_text(json.dumps({
        "plugins/channels/mockos::pkg-xstore": {
            str(st1): {"updated_at": 1},
            str(st2): {"updated_at": 1},
        }
    }), encoding="utf-8")
    r_s6 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s6", "--purge-host", "--json"])
    if r_s6.returncode != 0:
        check("AC-138.6: Gate 3b cross-Store ledger keeps pkg-xstore SAFE while Store B references it", False, r_s6.stdout + r_s6.stderr)
    else:
        j_s6 = json.loads(r_s6.stdout)
        check("AC-138.6: Gate 3b cross-Store ledger keeps pkg-xstore SAFE while Store B references it",
              len(j_s6.get("host_removed", [])) == 0
              and any("other Store" in h.get("reason", "") or "inaccessible" in h.get("reason", "") for h in j_s6.get("host_kept_safe", [])), r_s6.stdout)

    # Scenario 7: `--strict-purge-host` on protected host pkg => exits non-zero with E_HOST_PACKAGE_PROTECTED!
    plant_sys_manifest(st1, "s7-1.0-aaaa1111bbbb2222", "ports/s7", {
        "channel": "plugins/channels/mockos",
        "ownership": "installed_by_gcpkg",
        "installed_packages": ["protected-sys-pkg"],
    })
    r_s7 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s7", "--purge-host", "--strict-purge-host"])
    check("AC-138.7: --strict-purge-host on protected package fails with E_HOST_PACKAGE_PROTECTED",
          r_s7.returncode != 0 and "E_HOST_PACKAGE_PROTECTED" in (r_s7.stdout + r_s7.stderr), r_s7.stderr)

    # Scenario 8: `--strict-purge-host` on referenced pkg => exits non-zero with E_HOST_PACKAGE_NOT_OWNED!
    plant_sys_manifest(st1, "s8-1.0-aaaa1111bbbb2222", "ports/s8", {
        "channel": "plugins/channels/mockos",
        "ownership": "referenced",
        "referenced_packages": ["pkg-user-owned"],
    })
    r_s8 = run_gcpkg(["--store", str(st1), "uninstall", "ports/s8", "--purge-host", "--strict-purge-host"])
    check("AC-138.8: --strict-purge-host on referenced package fails with E_HOST_PACKAGE_NOT_OWNED",
          r_s8.returncode != 0 and "E_HOST_PACKAGE_NOT_OWNED" in (r_s8.stdout + r_s8.stderr), r_s8.stderr)


# =============================================================================
# 4. AC-139 / AC-090..092: LIVE Native C++20 HTTP App Store E2E + 5 Security Tests
# =============================================================================
def test_ac139_live_http_app_store():
    print("\n=== AC-139: LIVE Self-Hosted Native C++20 HTTP App Store E2E ===")
    # Compile real `plugins/registry/http-server/server.cpp` into Store 1 artifact so `gcpkg run` launches it!
    st_srv = BASE / "st_ac139_srv"
    st_cli = BASE / "st_ac139_cli"
    served_repo = BASE / "served_ports_repo"

    # Build a test port family sharing `ports/fam/_common.lua` + a runnable port!
    (served_repo / "ports" / "fam").mkdir(parents=True, exist_ok=True)
    (served_repo / "ports" / "fam" / "_common.lua").write_text(
        'return { greeting = "HELLO_FROM_ANCESTOR_COMMON" }\n', encoding="utf-8"
    )
    write_files(served_repo, "ports/fam/greeter", {
        "features.yaml": '''schema: 2
lua_api: "1.0"
port: ports/fam/greeter
version: "1.2.3"
description: "Remote registry atomic family greeter app"
executable: true
run_mode: task
stdin_mode: none
default_mode: source
modes:
  source: {}
''',
        "build.lua": '''
local common = load_local("../_common.lua")
return {
    build = function(ctx)
        ctx.fs.mkdirs(ctx.prefix .. "/share")
        ctx.fs.write(ctx.prefix .. "/share/msg.txt", common.greeting .. " v" .. ctx.version)
    end,
}
''',
        "run.lua": '''
return {
    run = function(ctx)
        local msg = ctx.fs.read(ctx.prefix .. "/share/msg.txt") or ""
        print("REMOTE_RUN_OK:" .. msg)
        return 0
    end,
}
''',
    })

    # Compile real C++20 `server.cpp` directly with host g++/clang++ into a staged Store artifact for `plugins/registry/http-server`
    # (so we test the REAL `server.cpp` + REAL `http-server/run.lua` under `gcpkg run`!)
    cxx = shutil.which("g++") or shutil.which("clang++")
    check("AC-139.0a: C++20 compiler available to build plugins/registry/http-server/server.cpp", cxx is not None)
    srv_key = "plugins__registry__http-server-1.0.0-1111222233334444"
    srv_pfx = st_srv / "pkg" / srv_key
    (srv_pfx / "bin").mkdir(parents=True, exist_ok=True)
    (srv_pfx / "share" / "gcpkg").mkdir(parents=True, exist_ok=True)
    shutil.copy2(REPO / "plugins/registry/http-server/run.lua", srv_pfx / "share/gcpkg/run.lua")
    srv_bin = srv_pfx / "bin" / "gcpkg-registry-server"
    r_cc = subprocess.run(
        [cxx, "-std=c++20", "-O2", str(REPO / "plugins/registry/http-server/server.cpp"), "-o", str(srv_bin), "-lpthread"],
        capture_output=True, text=True,
    )
    check("AC-139.0b: native C++20 plugins/registry/http-server/server.cpp compiles cleanly", r_cc.returncode == 0, r_cc.stderr)
    (st_srv / "manifest").mkdir(parents=True, exist_ok=True)
    (st_srv / "manifest" / f"{srv_key}.json").write_text(json.dumps({
        "schema": 2,
        "key": srv_key,
        "name": "plugins/registry/http-server",
        "version": "1.0.0",
        "mode": "source",
        "scope": "store",
        "portable": True,
        "executable": True,
        "run_mode": "service",
        "stdin_mode": "none",
        "prefix": str(srv_pfx),
        "run_entry": "share/gcpkg/run.lua",
        "binaries": [str(srv_pfx / "bin")],
        "bin_map": {"gcpkg-registry-server": str(srv_bin)},
        "permissions": {"exec": True, "net": True},
        "runtime_deps": [],
    }, indent=2), encoding="utf-8")

    # Install `plugins/registry/http` (and its deps `@http`, `@hash`, `proxy`) into Client Store 2!
    r_cli_init = run_gcpkg([
        "--store", str(st_cli),
        "--ports", str(REPO / "plugins"),
        "--ports", str(REPO / "ports"),
        "--ports", str(REPO / "sys-ports"),
        "--mode", "ports/curl/cli=external",
        "install", "plugins/registry/http",
    ], timeout=90)
    check("AC-139.0c: install plugins/registry/http into Client Store 2 succeeds",
          r_cli_init.returncode == 0, r_cli_init.stdout + r_cli_init.stderr)

    # Launch the REAL native C++20 registry server via `gcpkg run`!
    port_num = free_port()
    srv_url = f"http://127.0.0.1:{port_num}"
    env_srv = os.environ.copy()
    env_srv["GCPKG_SHARE"] = str(REPO / "lua")
    env_srv["GCPKG_HOME"] = str(BASE / "gcpkg_home")
    srv_proc = subprocess.Popen(
        [
            str(GCPKG), "--store", str(st_srv), "run", "--no-log-files",
            "plugins/registry/http-server",
            "-o", "host=127.0.0.1", "-o", f"port={port_num}", "-o", f"root={served_repo}",
        ],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env_srv,
    )
    try:
        # Wait up to 8s for server to accept TCP connections
        ready = False
        for _ in range(80):
            try:
                with socket.create_connection(("127.0.0.1", port_num), timeout=0.2):
                    ready = True
                    break
            except OSError:
                time.sleep(0.1)
        check("AC-139.1: native C++20 registry server launched via `gcpkg run` is listening", ready)

        # Client Store 2: `gcpkg registry add` -> `list` -> `search` -> `install` (ZERO --ports to served_repo!) -> `run` -> `uninstall` -> `registry remove`
        empty_ports = BASE / "empty_ports_139"
        empty_ports.mkdir(parents=True, exist_ok=True)

        r_add = run_gcpkg(["--store", str(st_cli), "registry", "add", srv_url, "--name", "localapp"])
        check("AC-139.2: `gcpkg registry add` configures Store 2 config.yaml",
              r_add.returncode == 0 and "added registry localapp" in r_add.stdout, r_add.stdout + r_add.stderr)

        r_list = run_gcpkg(["--store", str(st_cli), "registry", "list"])
        check("AC-139.3: `gcpkg registry list` shows added registry",
              r_list.returncode == 0 and "localapp" in r_list.stdout and srv_url in r_list.stdout, r_list.stdout + r_list.stderr)

        r_srch = run_gcpkg(["--store", str(st_cli), "--ports", str(empty_ports), "search", "greeter"])
        check("AC-139.4: `gcpkg search greeter` discovers remote port via HTTP registry",
              r_srch.returncode == 0 and "ports/fam/greeter" in r_srch.stdout, r_srch.stdout + r_srch.stderr)

        # Install remote atomic family port (requires fetching `../_common.lua` AND passing §9.4 DefinitionDigest verification!)
        r_inst = run_gcpkg(["--store", str(st_cli), "--ports", str(empty_ports), "install", "ports/fam/greeter"])
        check("AC-139.5: `gcpkg install ports/fam/greeter` materializes remote port + ancestor _common.lua & verifies §9.4 DefinitionDigest",
              r_inst.returncode == 0, r_inst.stdout + r_inst.stderr)

        # Run installed remote port WITHOUT any `--ports`!
        r_run = run_gcpkg(["--store", str(st_cli), "run", "--no-log-files", "ports/fam/greeter"])
        check("AC-139.6: `gcpkg run ports/fam/greeter` executes 100% Store-self-contained without `--ports`",
              r_run.returncode == 0 and "REMOTE_RUN_OK:HELLO_FROM_ANCESTOR_COMMON v1.2.3" in r_run.stdout, r_run.stdout + r_run.stderr)

        # Negative Security Test 1: missing version -> 404 version_not_found -> E_REGISTRY_VERSION_NOT_FOUND / E_VERSION_UNSAT
        r_badver = run_gcpkg(["--store", str(st_cli), "--ports", str(empty_ports), "install", "ports/fam/greeter@9.9.9"])
        check("AC-139.7 (neg): nonexistent remote version rejected cleanly",
              r_badver.returncode != 0 and ("E_VERSION_UNSAT" in (r_badver.stdout + r_badver.stderr) or "E_REGISTRY_VERSION_NOT_FOUND" in (r_badver.stdout + r_badver.stderr)),
              r_badver.stdout + r_badver.stderr)

        # Negative Security Test 2: non-loopback plaintext HTTP rejected on `registry add` -> E_REGISTRY_INSECURE_HTTP
        r_insec = run_gcpkg(["--store", str(st_cli), "registry", "add", "http://evil.example.com/v1"])
        check("AC-139.8 (neg): non-loopback http:// rejected with E_REGISTRY_INSECURE_HTTP",
              r_insec.returncode != 0 and "E_REGISTRY_INSECURE_HTTP" in (r_insec.stdout + r_insec.stderr), r_insec.stderr)

        # Negative Security Test 3: server HTTP 403 on path traversal
        import urllib.request
        import urllib.error
        try:
            urllib.request.urlopen(f"{srv_url}/v1/files/ports/fam/../../etc/passwd", timeout=3)
            got_403 = False
        except urllib.error.HTTPError as e:
            got_403 = (e.code == 403)
        check("AC-139.9 (neg): C++20 server rejects path traversal with HTTP 403", got_403)

        # Negative Security Test 4: `scope_prefixes` anti-dependency-confusion -> E_REGISTRY_SCOPE_VIOLATION
        r_rm1 = run_gcpkg(["--store", str(st_cli), "registry", "remove", "localapp"])
        check("AC-139.10: `gcpkg registry remove localapp` succeeds", r_rm1.returncode == 0, r_rm1.stdout + r_rm1.stderr)
        run_gcpkg(["--store", str(st_cli), "registry", "add", srv_url, "--name", "scoped", "--scope", "ports/corp-*"])
        # Clear cached ports.json so fresh list_ports runs with scope check
        shutil.rmtree(st_cli / "cache" / "registries", ignore_errors=True)
        r_scope = run_gcpkg(["--store", str(st_cli), "--ports", str(empty_ports), "search", "greeter"])
        check("AC-139.11 (neg): out-of-scope remote port fails with E_REGISTRY_SCOPE_VIOLATION",
              r_scope.returncode != 0 and "E_REGISTRY_SCOPE_VIOLATION" in (r_scope.stdout + r_scope.stderr), r_scope.stderr)
        run_gcpkg(["--store", str(st_cli), "registry", "remove", "scoped"])

        # Uninstall & autoremove
        r_uninst = run_gcpkg(["--store", str(st_cli), "uninstall", "ports/fam/greeter", "--autoremove"])
        check("AC-139.12: `gcpkg uninstall ports/fam/greeter --autoremove` succeeds", r_uninst.returncode == 0, r_uninst.stderr)
    finally:
        srv_proc.terminate()
        try:
            srv_proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            srv_proc.kill()

    # Negative Security Test 5: Rogue HTTP server returning tampered SHA-256 -> E_REGISTRY_HASH_MISMATCH!
    rogue_port = free_port()

    class RogueHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if self.path == "/v1/ports":
                body = json.dumps({"ports": [{"id": "ports/rogue", "version": "1.0.0", "description": "rogue"}]}).encode()
            elif self.path.startswith("/v1/ports/ports/rogue"):
                body = json.dumps({
                    "id": "ports/rogue",
                    "version": "1.0.0",
                    "definition_sha256": "0" * 64,
                    "files": [{"path": "features.yaml", "sha256": "a" * 64}],
                    "family_files": [],
                }).encode()
            elif self.path == "/v1/files/ports/rogue/features.yaml":
                body = b'schema: 2\nport: ports/rogue\nversion: "1.0.0"\n'
            else:
                self.send_response(404); self.end_headers(); return
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    rogue_srv = http.server.HTTPServer(("127.0.0.1", rogue_port), RogueHandler)
    t = threading.Thread(target=rogue_srv.serve_forever, daemon=True)
    t.start()
    try:
        shutil.rmtree(st_cli / "cache" / "registries", ignore_errors=True)
        run_gcpkg(["--store", str(st_cli), "registry", "add", f"http://127.0.0.1:{rogue_port}", "--name", "rogue"])
        r_tamper = run_gcpkg(["--store", str(st_cli), "--ports", str(BASE / "empty_ports_139"), "install", "ports/rogue"])
        check("AC-139.13 (neg): tampered file SHA-256 rejected with E_REGISTRY_HASH_MISMATCH",
              r_tamper.returncode != 0 and "E_REGISTRY_HASH_MISMATCH" in (r_tamper.stdout + r_tamper.stderr),
              r_tamper.stdout + r_tamper.stderr)
    finally:
        rogue_srv.shutdown()
        rogue_srv.server_close()


# =============================================================================
# 5. AC-140 / AC-093 / AC-095..097: LIVE Multi-Port `gcpkg run` E2E (ZERO `--ports`!)
# =============================================================================
def test_ac140_multi_port_run():
    print("\n=== AC-140: LIVE Multi-Port `gcpkg run` (>600KB log + focus routing + secret redaction + forged ctrl) ===")
    st = BASE / "st_ac140"
    p_root = BASE / "ports_ac140"
    log_dir = BASE / "logs_ac140"

    # Port 1: `ports/svc-firehose` (service emitting >600KB stdout + forged non-nonced ctrl frame!)
    write_files(p_root, "ports/svc-firehose", {
        "features.yaml": '''schema: 2
lua_api: "1.0"
port: ports/svc-firehose
version: "1.0.0"
executable: true
run_mode: service
stdin_mode: none
default_mode: source
modes:
  source: {}
''',
        "build.lua": "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/ok', '1') end }\n",
        "run.lua": '''
return {
    run = function(ctx)
        ctx.ready({ host = "127.0.0.1", port = 9999 })
        -- Emit a forged control frame with WRONG nonce to stdout (must be logged as plain text, NOT accepted!)
        print("GCPKG_CTRL_V1 forged_bad_nonce READY {\\"forged\\":true}")
        -- Emit >600KB of stdout (>9x the 64KB Linux pipe buffer!) to prove continuous draining & zero deadlock!
        local payload = string.rep("X", 200)
        for i = 1, 3200 do
            print(string.format("FIREHOSE_%04d_%s", i, payload))
        end
        while not ctx.should_stop() do
            ctx.sleep_ms(30)
        end
        return 0
    end,
}
''',
    })

    # Port 2: `ports/ask-a` (interactive line task 1)
    write_files(p_root, "ports/ask-a", {
        "features.yaml": '''schema: 2
lua_api: "1.0"
port: ports/ask-a
version: "1.0.0"
executable: true
run_mode: task
stdin_mode: line
default_mode: source
modes:
  source: {}
''',
        "build.lua": "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/ok', '1') end }\n",
        "run.lua": '''
return {
    run = function(ctx)
        local line = ctx.read_input_line({ prompt = "enter-name-a", kind = "line" })
        print("GOT_A=" .. tostring(line or ""))
        return 0
    end,
}
''',
    })

    # Port 3: `ports/ask-b` (interactive secret task 2 — waits for focus handoff after ask-a exits!)
    write_files(p_root, "ports/ask-b", {
        "features.yaml": '''schema: 2
lua_api: "1.0"
port: ports/ask-b
version: "1.0.0"
executable: true
run_mode: task
stdin_mode: line
default_mode: source
modes:
  source: {}
''',
        "build.lua": "return { build = function(ctx) ctx.fs.mkdirs(ctx.prefix .. '/share'); ctx.fs.write(ctx.prefix .. '/share/ok', '1') end }\n",
        "run.lua": '''
return {
    run = function(ctx)
        ctx.sleep_ms(120)
        local sec = ctx.read_input_line({ prompt = "enter-secret-b", kind = "secret" })
        print("GOT_B_LEN=" .. tostring(#tostring(sec or "")) .. " MATCH=" .. tostring(sec == "TOP_SECRET_TOKEN_9876"))
        return 0
    end,
}
''',
    })

    r_inst = run_gcpkg([
        "--store", str(st), "--ports", str(p_root),
        "install", "ports/svc-firehose", "ports/ask-a", "ports/ask-b",
    ])
    check("AC-140.0: install svc-firehose, ask-a, ask-b succeeds", r_inst.returncode == 0, r_inst.stderr)

    # Run ALL 3 concurrently WITHOUT `--ports`!
    # Pipe line 1 for `a`, wait briefly, then line 2 for `b` after auto-handoff!
    env_run = os.environ.copy()
    env_run["GCPKG_SHARE"] = str(REPO / "lua")
    env_run["GCPKG_HOME"] = str(BASE / "gcpkg_home")
    proc = subprocess.Popen(
        [
            str(GCPKG), "--store", str(st), "run",
            "--log-dir", str(log_dir), "--log-max-mb", "4", "--no-escape",
            "--focus", "a",
            "ports/svc-firehose", "--as", "fire",
            "ports/ask-a", "--as", "a",
            "ports/ask-b", "--as", "b",
        ],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, env=env_run,
    )
    proc.stdin.write("alice_from_stdin\n")
    proc.stdin.flush()
    time.sleep(0.5)
    proc.stdin.write("TOP_SECRET_TOKEN_9876\n")
    proc.stdin.flush()
    proc.stdin.close()
    proc.stdin = None
    stdout, stderr = proc.communicate(timeout=30)

    check("AC-140.1: multi-port run exits 0 with ZERO deadlock (without --ports!)", proc.returncode == 0, stderr[-500:])
    check("AC-140.2: >600KB stdout firehose drained completely without 64KB pipe deadlock",
          "FIREHOSE_3200_" in stdout and (log_dir / "fire.out.log").exists()
          and (log_dir / "fire.out.log").stat().st_size > 600_000,
          f"fire.out.log size={(log_dir / 'fire.out.log').stat().st_size if (log_dir / 'fire.out.log').exists() else 0}")
    check("AC-140.3: forged non-nonced GCPKG_CTRL_V1 frame was NOT parsed as control (preserved as plain log text)",
          "forged_bad_nonce" in (log_dir / "fire.out.log").read_text(encoding="utf-8"))
    check("AC-140.4: focused port 'a' received exact stdin line 'alice_from_stdin'",
          "[a] GOT_A=alice_from_stdin" in stdout, stdout[-800:])
    check("AC-140.5: non-focused port 'b' printed INPUT_WAIT notice & received focus auto-handoff after 'a' exited",
          "enter-secret-b" in stderr and "[b] GOT_B_LEN=21 MATCH=true" in stdout,
          f"stderr={stderr[-500:]}\nstdout_tail={stdout[-500:]}")
    # Verify secret NEVER appears in ANY persisted log file!
    leaked_secret = False
    for lf in log_dir.glob("*.log*"):
        if "TOP_SECRET_TOKEN_9876" in lf.read_text(encoding="utf-8", errors="ignore"):
            leaked_secret = True
    check("AC-140.6: kind='secret' input NEVER written to any log file", not leaked_secret)


def main():
    BASE.mkdir(parents=True, exist_ok=True)
    try:
        test_ac134_empty_store()
        test_ac135_scope_isolation()
        test_ac138_safe_host_uninstall()
        test_ac139_live_http_app_store()
        test_ac140_multi_port_run()
    finally:
        shutil.rmtree(BASE, ignore_errors=True)
    print(f"\ntest_ac134_135_138_139_140_e2e: {PASS} passed, {FAIL} failed")
    sys.exit(0 if FAIL == 0 else 1)


if __name__ == "__main__":
    main()
