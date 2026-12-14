#!/usr/bin/env python3
"""
Mandatory Repository-Wide Host-Path Isolation & Permission Audit Gate (Boundary #87).

Scans EVERY source, Lua, and YAML file under:
  Source/, lua/, plugins/, sys-ports/, ports/

Detects any reference to suspicious host OS directories (/usr, /lib, /lib64, /libexec,
/opt, /etc, /bin, /sbin, /proc, /sys, /dev, /boot, /var, /System, /Library, /system,
/vendor, C:/Program Files, C:/Windows, C:/Users), wildcard permissions (fs_read: "*",
fs_write: "*"), allow_external_symlink: true, or host getenv("PATH").

POLICY (strict):
  1. EVERY match MUST have an explicit, reviewed entry in EXEMPTIONS below with a
     category, justification, and allowed tag set — otherwise this test FAILS (exit 1).
  2. Stale entries in EXEMPTIONS that no longer match any file/tag ALSO FAIL (exit 1).
  3. Non-channel ports/plugins are NEVER permitted to hold `fs_read: "*"` or `fs_write: "*"`.

Run:
  python tests/test_host_isolation_audit.py
"""
import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCAN_ROOTS = ("Source", "lua", "plugins", "sys-ports", "ports")
SCAN_EXTS = (".c", ".cc", ".cpp", ".h", ".hpp", ".lua", ".yaml", ".yml", ".sh", ".py")

# Precision pattern definitions: (tag, compiled_regex)
PATTERNS = [
    (
        "unix_host_path",
        re.compile(
            r"""(?<![A-Za-z0-9_.\-])["']/(usr|lib|lib64|libexec|opt|etc|bin|sbin|proc|sys|dev|boot|var|System|Library|system|vendor)(/[^"'\n]*)?["']"""
        ),
    ),
    (
        "win_host_path",
        re.compile(
            r"""["'][A-Za-z]:[/\\]+(Program Files|Program Files \(x86\)|Windows|ProgramData|Users[/\\])[^"'\n]*["']""",
            re.IGNORECASE,
        ),
    ),
    (
        "wildcard_fs_read",
        re.compile(r"""^\s*fs_read\s*:\s*["']?\*["']?\s*(#.*)?$"""),
    ),
    (
        "wildcard_fs_write",
        re.compile(r"""^\s*fs_write\s*:\s*["']?\*["']?\s*(#.*)?$"""),
    ),
    (
        "allow_external_symlink",
        re.compile(r"""^\s*allow_external_symlink\s*:\s*true\b"""),
    ),
    (
        "getenv_path",
        re.compile(r"""\b(os|sys)\.getenv\s*\(\s*["']PATH["']\s*\)|safe_getenv\s*\(\s*["']PATH["']\s*\)"""),
    ),
]

# Non-host concatenation patterns inside Lua strings (e.g., `ctx.prefix .. "/lib"`, `d.key .. "/bin/foo"`).
RELATIVE_CONCAT_RE = re.compile(
    r"""\.\.\s*["']/(usr|lib|lib64|libexec|opt|etc|bin|sbin|var|vendor|lib[a-z0-9_.\-*]+)(/[^"'\n]*)?["']""",
    re.IGNORECASE,
)


def is_comment_line(rel_path: str, line: str) -> bool:
    s = line.strip()
    if rel_path.endswith(".lua"):
        return s.startswith("--")
    if rel_path.endswith((".c", ".cc", ".cpp", ".h", ".hpp")):
        return s.startswith("//") or s.startswith("*") or s.startswith("/*")
    if rel_path.endswith((".yaml", ".yml", ".sh", ".py")):
        return s.startswith("#")
    return False


# =============================================================================
# EXPLICIT REVIEWED EXEMPTIONS TABLE
# Any file NOT listed here (or triggering a tag not in allowed_tags) FAILS!
# =============================================================================
EXEMPTIONS = {
    # --- 1. Microkernel OS primitives, safety denylists, and host identity ---
    "Source/Core/Engine.cpp": {
        "category": "microkernel_primitive",
        "allowed_tags": {"unix_host_path"},
        "reason": "Reads /proc/self/exe on Linux to locate the gcpkg executable itself.",
    },
    "Source/Core/Process.cpp": {
        "category": "microkernel_primitive",
        "allowed_tags": {"unix_host_path"},
        "reason": "Reads /proc/<pid>/stat for process-tree cleanup; cleanEnv==false fallback PATH.",
    },
    "lua/gcpkg/sim_env.lua": {
        "category": "formal_virtual_simulator",
        "allowed_tags": {"unix_host_path", "win_host_path"},
        "reason": "In-memory VirtualFS mock OS/stdlib/driver layout strictly inside formal-test simulator; never accesses real host filesystem (enforced by C++20 hard-abort + Seccomp-BPF).",
    },
    "lua/gcpkg/cli.lua": {
        "category": "microkernel_security_denylist",
        "allowed_tags": {"unix_host_path", "win_host_path"},
        "reason": "Hardcoded DENYLIST of protected OS root paths that gcpkg refuses to delete/mutate.",
    },
    "lua/gcpkg/safety.lua": {
        "category": "microkernel_security_denylist",
        "allowed_tags": {"unix_host_path", "win_host_path"},
        "reason": "Safety verifier & --safe interceptor denylist of protected OS system roots.",
    },
    "lua/gcpkg/exec.lua": {
        "category": "microkernel_primitive",
        "allowed_tags": {"getenv_path"},
        "reason": "Reads PATH ONLY when clean_env ~= true (authorized host channel execution).",
    },
    "lua/gcpkg/store.lua": {
        "category": "microkernel_host_identity",
        "allowed_tags": {"unix_host_path"},
        "reason": "Reads /etc/hostname and /etc/machine-id strictly to compute immutable host_id.",
    },

    # --- 2. CPU architecture read-only ISA probes (/proc/cpuinfo) ---
    "plugins/arch/aarch64/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/aarch64/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/armv7/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/armv7/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/loongarch64/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/loongarch64/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/ppc64/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/ppc64/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/ppc64le/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/ppc64le/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/riscv64/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/riscv64/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/x86_64/features.yaml": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},
    "plugins/arch/x86_64/plugin.lua": {"category": "arch_cpuinfo_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/cpuinfo ISA feature probe."},

    # --- 3. OS kernel/distro read-only facts & dynamic linker identity ---
    "plugins/os/linux/features.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/sys/kernel/osrelease & /etc/os-release."},
    "plugins/os/linux/plugin.lua": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/sys/kernel/osrelease & /etc/os-release."},
    "plugins/os/freebsd/facts.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "FreeBSD ELF dynamic linker path /libexec/ld-elf.so.1."},
    "plugins/os/freebsd/features.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /etc/os-release."},
    "plugins/os/freebsd/plugin.lua": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /etc/os-release & /libexec/ld-elf.so.1."},
    "plugins/os/macos/facts.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "macOS dyld path /usr/lib/dyld."},
    "plugins/os/macos/features.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only SystemVersion.plist."},
    "plugins/os/macos/plugin.lua": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only SystemVersion.plist & /usr/lib/dyld."},
    "plugins/os/android/facts.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Android Bionic linker paths /system/bin/linker*."},
    "plugins/os/android/features.yaml": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /system/build.prop & /vendor/build.prop."},
    "plugins/os/android/plugin.lua": {"category": "os_kernel_probe", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /system/build.prop, /vendor/build.prop & linker paths."},
    "plugins/acquire/curl-http/plugin.lua": {"category": "posix_null_device", "allowed_tags": {"unix_host_path"}, "reason": "POSIX /dev/null sink for curl -o /dev/null HTTP HEAD probe."},
    "plugins/acquire/gnu-patch/plugin.lua": {"category": "posix_null_device", "allowed_tags": {"unix_host_path"}, "reason": "Recognizes unified diff /dev/null sentinel when creating/deleting files."},
    "plugins/sandbox/linux-bwrap/plugin.lua": {"category": "os_sandbox_mount", "allowed_tags": {"unix_host_path"}, "reason": "Bubblewrap namespace mount flags --proc /proc --dev /dev."},
    "plugins/store/adb/plugin.lua": {"category": "remote_store_probe", "allowed_tags": {"unix_host_path"}, "reason": "Android ADB target linker path /system/bin/linker*."},
    "plugins/store/ssh/facts.yaml": {"category": "remote_store_probe", "allowed_tags": {"unix_host_path"}, "reason": "Remote SSH target dynamic linker probe candidates."},

    # --- 4. Kernel-coupled libc / dynamic-loader ABI boundary plugins ---
    "plugins/runtime/bionic/facts.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Android Bionic linker paths."},
    "plugins/runtime/bionic/features.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /system/bin for Bionic linker detection."},
    "plugins/runtime/bionic/plugin.lua": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Bionic ELF PT_INTERP matching."},
    "plugins/runtime/darwin-libsystem/facts.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "macOS kernel-coupled libSystem.B.dylib & dyld ABI."},
    "plugins/runtime/darwin-libsystem/plugin.lua": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "macOS Mach-O libSystem.B.dylib & dyld matching."},
    "plugins/runtime/freebsd-libc/facts.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "FreeBSD ELF dynamic linker path."},
    "plugins/runtime/freebsd-libc/features.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /lib & /libexec for host FreeBSD libc symbol ceiling."},
    "plugins/runtime/freebsd-libc/plugin.lua": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "FreeBSD /lib/libc.so.7 symbol ceiling & PT_INTERP check."},
    "plugins/runtime/glibc/facts.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Host glibc dynamic linker & libc.so.6 symbol ceiling paths."},
    "plugins/runtime/glibc/features.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only host glibc symbol ceiling inspection when artifact links host libc.so.6."},
    "plugins/runtime/glibc/plugin.lua": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "ELF PT_INTERP recognition for glibc/bionic."},
    "plugins/runtime/musl/facts.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "musl ld-musl-*.so.1 interpreter path table."},
    "plugins/runtime/musl/features.yaml": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /lib for ld-musl loader fallback when no sysroot."},
    "plugins/runtime/musl/plugin.lua": {"category": "kernel_libc_boundary", "allowed_tags": {"unix_host_path"}, "reason": "ELF PT_INTERP recognition for musl/bionic."},

    # --- 5. Irreplaceable physical GPU kernel driver / ICD boundaries ---
    "plugins/hw/cuda/facts.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/driver/nvidia/version kernel driver boundary."},
    "plugins/hw/cuda/features.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/driver/nvidia/version kernel driver boundary."},
    "plugins/hw/cuda/plugin.lua": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /proc/driver/nvidia/version kernel driver boundary."},
    "plugins/hw/metal/features.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only macOS /System/Library/Frameworks Metal presence."},
    "plugins/hw/rocm/facts.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /sys/class/kfd/kfd/topology/nodes AMDGPU kernel boundary."},
    "plugins/hw/rocm/features.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /sys/class/kfd/kfd/topology AMDGPU kernel boundary."},
    "plugins/hw/rocm/plugin.lua": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only /sys/class/kfd/kfd/topology/nodes AMDGPU kernel boundary."},
    "plugins/hw/vulkan/facts.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only GPU vendor Vulkan ICD JSON dirs (/usr/share/vulkan/icd.d, /etc/vulkan/icd.d)."},
    "plugins/hw/vulkan/features.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Read-only GPU vendor Vulkan ICD JSON dirs (/usr/share/vulkan/icd.d, /etc/vulkan/icd.d)."},
    "sys-ports/nvidia-driver/facts.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Kernel-coupled host NVIDIA driver library projection (runtime_contract: host_provided)."},
    "sys-ports/amdgpu-driver/facts.yaml": {"category": "hw_kernel_boundary", "allowed_tags": {"unix_host_path"}, "reason": "Kernel-coupled host AMDGPU driver library projection (runtime_contract: host_provided)."},

    # --- 6. Authorized explicit external/OS package channels (`plugins/channels/*`) ---
    "plugins/channels/apk/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (apk)."},
    "plugins/channels/apt/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (apt)."},
    "plugins/channels/brew/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (brew)."},
    "plugins/channels/choco/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (choco)."},
    "plugins/channels/conan/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit external package channel (conan)."},
    "plugins/channels/dnf/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (dnf)."},
    "plugins/channels/external/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit read-only external host tool projection channel."},
    "plugins/channels/external/plugin.lua": {"category": "authorized_channel", "allowed_tags": {"unix_host_path", "getenv_path"}, "reason": "Explicit mode=external binary discovery on host PATH."},
    "plugins/channels/macports/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (macports)."},
    "plugins/channels/nix/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit external package channel (nix)."},
    "plugins/channels/pacman/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (pacman)."},
    "plugins/channels/pkg/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (pkg)."},
    "plugins/channels/pkgconfig/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit external host pkg-config importer channel."},
    "plugins/channels/pkgconfig/plugin.lua": {"category": "authorized_channel", "allowed_tags": {"unix_host_path"}, "reason": "System include/lib path filter table inside channels/pkgconfig."},
    "plugins/channels/scoop/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (scoop)."},
    "plugins/channels/vcpkg/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit external package channel (vcpkg)."},
    "plugins/channels/winget/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (winget)."},
    "plugins/channels/zypper/features.yaml": {"category": "authorized_channel", "allowed_tags": {"wildcard_fs_read", "allow_external_symlink"}, "reason": "Explicit OS package manager channel (zypper)."},

    # --- 7. Declarative `mode=external` probe candidates & thin OS CLI wrappers ---
    "sys-ports/brew-cli/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external thin wrapper for host brew CLI."},
    "sys-ports/brew-cli/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external probe search_dirs for brew CLI."},
    "sys-ports/codesign-cli/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external thin wrapper for macOS /usr/bin/codesign."},
    "sys-ports/codesign-cli/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external probe search_dirs for macOS codesign."},
    "sys-ports/macports-cli/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external thin wrapper for host MacPorts CLI."},
    "sys-ports/macports-cli/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external probe search_dirs for MacPorts CLI."},
    "ports/ca-certificates/facts.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external Stage-0 host CA bundle copy candidates."},
    "ports/ca-certificates/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Narrow read-only fs_read allowlist for Stage-0 CA bundle copy."},
    "ports/tzdata/facts.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external zoneinfo copy candidates."},
    "ports/tzdata/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Narrow read-only fs_read allowlist for zoneinfo copy."},
    "ports/noto-fonts/facts.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path", "win_host_path"}, "reason": "mode=external font directory copy candidates."},
    "ports/noto-fonts/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Narrow read-only fs_read allowlist for font copy."},
    "ports/icu-data/facts.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "mode=external ICU data copy candidates."},
    "ports/icu-data/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Narrow read-only fs_read allowlist for ICU data copy."},
    "ports/llvm-project/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path", "win_host_path"}, "reason": "Declarative mode=external Stage-0 LLVM root_candidates."},
    "ports/golang/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external Stage-0 Go root_candidates."},
    "ports/cuda-toolkit--nvidia/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external CUDA Toolkit root_candidates."},
    "ports/cuda-toolkit--nvidia/cudart/facts.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external libcudart copy candidates."},
    "ports/cuda-toolkit--nvidia/cudart/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external CUDA root_candidates."},
    "ports/rocm--amd/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external ROCm root_candidates."},
    "ports/rocm--amd/headers/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external ROCm headers root_candidates."},
    "ports/rocm--amd/hip-runtime/features.yaml": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "Declarative mode=external HIP runtime root_candidates."},
    "ports/cann--huawei/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only Huawei Ascend CANN SDK probe default."},
    "ports/cpu-z--cpuid/build.lua": {"category": "external_mode_probe", "allowed_tags": {"win_host_path"}, "reason": "External-only proprietary Windows CPU-Z probe default."},
    "ports/dahuaplayer--dahuatech/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only proprietary Dahua PlaySDK probe default."},
    "ports/filelocator--mythicsoft/build.lua": {"category": "external_mode_probe", "allowed_tags": {"win_host_path"}, "reason": "External-only proprietary Windows FileLocator probe default."},
    "ports/gcc--gnu/gdc/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only GDC frontend probe default."},
    "ports/gcc--gnu/gfortran/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only GFortran frontend probe default."},
    "ports/gpu-z--techpowerup/build.lua": {"category": "external_mode_probe", "allowed_tags": {"win_host_path"}, "reason": "External-only proprietary Windows GPU-Z probe default."},
    "ports/neatdm--neatdownloadmanager/build.lua": {"category": "external_mode_probe", "allowed_tags": {"win_host_path"}, "reason": "External-only proprietary Windows NeatDM probe default."},
    "ports/nv-codec-sdk--nvidia/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only proprietary NVIDIA Video Codec SDK probe default."},
    "ports/oneapi/sdk/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only proprietary Intel oneAPI SDK probe default."},
    "ports/speedmanager--telekom/build.lua": {"category": "external_mode_probe", "allowed_tags": {"win_host_path"}, "reason": "External-only proprietary Windows SpeedManager probe default."},
    "ports/tensorrt--nvidia/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only proprietary NVIDIA TensorRT SDK probe default."},
    "ports/unreal-engine--epicgames/build.lua": {"category": "external_mode_probe", "allowed_tags": {"unix_host_path"}, "reason": "External-only proprietary Unreal Engine SDK probe default."},
    "ports/utorrent--bittorrent/build.lua": {"category": "external_mode_probe", "allowed_tags": {"win_host_path"}, "reason": "External-only proprietary Windows uTorrent probe default."},

    # --- 8. Compile-time C preprocessor macro string defaults (NOT host directory scans) ---
    "ports/coreutils--gnu/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Fallback logical prefix string when ctx.final_prefix is absent."},
    "ports/git--git/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Fallback logical prefix string for Git compile macros."},
    "ports/git--git/platform_macros.yaml": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time SHELL_PATH / PROCFS_EXECUTABLE_PATH C macros."},
    "ports/libwebsockets--warmcat/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time LWS_OPENSSL_CLIENT_CERTS C macro default."},
    "ports/openocd/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time JIM_INSTALL_PREFIX / TCL_LIBRARY C macro defaults."},
    "ports/openssh--openssh/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time SSHDIR / _PATH_SFTP_SERVER C macro defaults."},
    "ports/openssh--openssh/platform_macros.yaml": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time USER_PATH C macro default."},
    "ports/openssl/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Fallback logical prefix string for OpenSSL OPENSSLDIR macro."},
    "ports/patch--gnu/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Fallback logical prefix string for GNU patch compile macros."},
    "ports/tar--gnu/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Fallback logical prefix string for GNU tar compile macros."},
    "ports/vulkan--khronosgroup/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time FALLBACK_CONFIG_DIRS / FALLBACK_DATA_DIRS / SYSCONFDIR C macros for Vulkan ICD loader."},
    "sys-ports/libattr--savannah/build.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time SYSCONFDIR C macro."},
    "sys-ports/libattr--savannah/cli/build.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time LOCALEDIR C macro."},
    "sys-ports/libcap--kernel/cli/build.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time SHELL C macro."},
    "sys-ports/libnl--thom311/_common.lua": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time SYSCONFDIR C macro."},
    "sys-ports/ncurses--gnu/platform_macros.yaml": {"category": "c_macro_string_default", "allowed_tags": {"unix_host_path"}, "reason": "Compile-time TERMINFO / TERMINFO_DIRS C macros."},

    # --- 9. Dummy string literals in standalone C example main.c tests ---
    "ports/pkgconf/libpkgconf/examples/client_and_tuple/main.c": {"category": "example_test_literal", "allowed_tags": {"unix_host_path"}, "reason": "Unit test dummy string literal '/opt/gcpkg' for pkgconf_tuple_add."},
    "sys-ports/libdaemon--0pointer/examples/ident_and_signal/main.c": {"category": "example_test_literal", "allowed_tags": {"unix_host_path"}, "reason": "Unit test dummy argv0 string literal '/usr/sbin/myservice'."},
    "sys-ports/libresmgr--debian/examples/resmgr_api_link/main.c": {"category": "example_test_literal", "allowed_tags": {"unix_host_path"}, "reason": "Unit test dummy '/dev/null' argument to rsm_open_device."},
}


def scan_repo():
    findings = {}
    scanned_files = 0
    for root_dir in SCAN_ROOTS:
        abs_root = os.path.join(REPO_ROOT, root_dir)
        if not os.path.isdir(abs_root):
            continue
        for cur, subdirs, files in os.walk(abs_root):
            subdirs[:] = [d for d in sorted(subdirs) if d not in (".git", "build", "__pycache__", "node_modules")]
            for fn in sorted(files):
                if not (fn.endswith(SCAN_EXTS) or fn == "CMakeLists.txt"):
                    continue
                full = os.path.join(cur, fn)
                rel = os.path.relpath(full, REPO_ROOT).replace("\\", "/")
                scanned_files += 1
                try:
                    lines = open(full, encoding="utf-8", errors="replace").read().splitlines()
                except OSError:
                    continue
                for lineno, line in enumerate(lines, 1):
                    if is_comment_line(rel, line):
                        continue
                    # Ignore relative Lua string concatenations like `prefix .. "/vendor"` or `libdir .. "/libfoo.*"`
                    cleaned = RELATIVE_CONCAT_RE.sub("", line)
                    for tag, rx in PATTERNS:
                        if rx.search(cleaned):
                            # Ignore pure descriptive string in ports/json-c/build.lua test note
                            if rel == "ports/json-c/build.lua" and "diffs its output" in line:
                                continue
                            findings.setdefault(rel, []).append((lineno, tag, line.strip()[:120]))
    return findings, scanned_files


def main() -> int:
    findings, scanned_files = scan_repo()
    unexempted = []
    disallowed_wildcard = []
    stale = []

    for rel, hits in sorted(findings.items()):
        tags_found = {t for _, t, _ in hits}
        # Hard policy rule: non-channel files may NEVER hold wildcard fs_read / fs_write
        if ("wildcard_fs_read" in tags_found or "wildcard_fs_write" in tags_found) and not rel.startswith("plugins/channels/"):
            disallowed_wildcard.append((rel, hits))
        ex = EXEMPTIONS.get(rel)
        if not ex:
            unexempted.append((rel, hits))
        else:
            extra_tags = tags_found - set(ex["allowed_tags"])
            if extra_tags:
                unexempted.append((rel, [h for h in hits if h[1] in extra_tags]))

    for rel, ex in sorted(EXEMPTIONS.items()):
        if rel not in findings:
            stale.append((rel, "no longer matches any host-path/permission pattern"))
        else:
            tags_found = {t for _, t, _ in findings[rel]}
            unused_tags = set(ex["allowed_tags"]) - tags_found
            if unused_tags:
                stale.append((rel, f"unused allowed_tags: {sorted(unused_tags)}"))

    print(f"[host-isolation-audit] Scanned {scanned_files} files across {', '.join(SCAN_ROOTS)}")
    print(f"[host-isolation-audit] Matched files: {len(findings)} | Explicit exemptions: {len(EXEMPTIONS)}")

    failed = False
    if disallowed_wildcard:
        failed = True
        print("\nFAIL: Non-channel files with forbidden wildcard fs_read/fs_write='*':")
        for rel, hits in disallowed_wildcard:
            for ln, tag, txt in hits:
                print(f"  - {rel}:{ln} [{tag}] {txt}")

    if unexempted:
        failed = True
        print(f"\nFAIL: {len(unexempted)} file(s) with UNEXEMPTED suspicious host paths or permissions:")
        for rel, hits in unexempted:
            for ln, tag, txt in hits[:5]:
                print(f"  - {rel}:{ln} [{tag}] {txt}")

    if stale:
        failed = True
        print(f"\nFAIL: {len(stale)} STALE exemption(s) in tests/test_host_isolation_audit.py:")
        for rel, why in stale:
            print(f"  - {rel}: {why}")

    if failed:
        print("\n[host-isolation-audit] FAILED! Fix the host leaks or add an explicitly justified exemption.")
        return 1

    print("[host-isolation-audit] PASS: 0 unexempted host-path leaks, 0 forbidden wildcards, 0 stale exemptions!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
