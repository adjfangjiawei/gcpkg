#!/usr/bin/env python3
"""
Mandatory Repo-Wide Atomicity & Port-Hygiene Audit Gate (Boundary 88 / Redline 6).

Enforces 5 strict invariants across every port in `ports/` and `sys-ports/`:
  1. HARD CRASH (> 5 source files): Every atomic unit (`build.lua` `sources = {...}`
     and `_common.lua` `SOURCE_MAP` / source tables) processing > 5 source files MUST
     immediately fail unless explicitly declared `allow_over_5_sources` AND explicitly
     whitelisted in `EXEMPT_OVER_5_FILES` with a documented justification.
  2. HARD CRASH (Near-Duplicate Ports): Detects pairs/groups of ports targeting the
     same upstream GitHub/GitLab repository (top-level vs top-level AND top-level vs
     another family's sub-port) or identical non-generic homepage. Any unexempted
     duplicate group MUST immediately fail.
  3. HARD CRASH (Vendored 3rd-Party Code): Detects ports that compile/install/enable
     vendored third-party libraries (`third_party/`, `3rdparty/`, `vendor/`, `bundled/`,
     `extern/`, `-D...BUNDLED=ON`, `-Duse_vendored_libs=true`, or iconic 3rd-party files
     like `cJSON.c`, `xxhash.c`, `stb_image.h`, `sqlite3.c`, `miniz.c`, etc.) instead of
     depending on the canonical Store port. Any unexempted hit MUST immediately fail.
  4. FULL SCAN (`< 10` sub-ports per family): Scans all families and reports every
     family with `< 10` atomic sub-directories (high probability of poor atomization).
     Use `--strict-lt10` to hard-fail on any `< 10` family.
  5. FULL SCAN (`*/*/_common.lua` `< 500` lines): Scans all `_common.lua` files and
     reports every one with `< 500` lines (high probability of shallow atomization).
     Use `--strict-common` to hard-fail on any `< 500` line `_common.lua`.

Zero silent drift: stale exemptions ALSO cause a hard test failure!
"""
import argparse
import json
import os
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

SRC_EXT_RE = re.compile(r'["\']([^"\']+\.(?:c|cc|cpp|cxx|c\+\+|m|mm|s|S|asm))["\']')
SOURCE_MAP_RE = re.compile(
    r'\[\s*["\']([^"\']+\.(?:c|cc|cpp|cxx|c\+\+|m|mm|s|S|asm))["\']\s*\]\s*=\s*["\']([^"\']+)["\']'
)
GITHUB_REPO_RE = re.compile(
    r'(?:github\.com|codeload\.github\.com)/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)', re.I
)
GITLAB_REPO_RE = re.compile(r'gitlab\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)', re.I)

GENERIC_HOMEPAGES = {
    "gnu.org", "www.gnu.org", "savannah.gnu.org", "savannah.nongnu.org",
    "kernel.org", "www.kernel.org", "freedesktop.org", "www.freedesktop.org",
    "apache.org", "www.apache.org", "llvm.org", "x.org", "www.x.org",
    "khronos.org", "www.khronos.org", "sourceforge.net", "github.com",
    "gitlab.com", "pypi.org", "crates.io", "npmjs.com", "gnome.org",
    "kde.org", "qt.io", "boost.org", "www.boost.org", "nvidia.com",
    "developer.nvidia.com", "amd.com", "intel.com", "microsoft.com",
    "apple.com", "google.com", "mozilla.org", "oracle.com", "redhat.com",
    "debian.org", "ubuntu.com", "archlinux.org", "freebsd.org",
}

VENDOR_DIR_RE = re.compile(
    r'["\']([^"\'\n]*(?:/|\b)(?:third_party|3rdparty|3rd_party|thirdparty|vendor|vendored|bundled|extern|subprojects|extlibs|3rd-party)/[^"\'\n]+)["\']',
    re.I,
)

VENDOR_FLAG_ON_RE = re.compile(
    r'(?:-D[A-Za-z0-9_]*(?:BUNDLED|VENDORED|INTERNAL|EMBEDDED|OWN_|BUILTIN_)[A-Za-z0-9_]*=(?:ON|TRUE|1)\b'
    r'|-D[A-Za-z0-9_]*(?:USE_SYSTEM|SYSTEM_|EXTERNAL_)[A-Za-z0-9_]*=(?:OFF|FALSE|0)\b'
    r'|-Duse_vendored_libs=true\b'
    r'|--with-included-[a-z0-9_-]+'
    r'|--enable-bundled-[a-z0-9_-]+'
    r'|--without-system-[a-z0-9_-]+)',
    re.I,
)

# Basename-exact iconic vendored 3rd-party files: (regex on quoted path, canonical stem, friendly label)
ICONIC_VENDORED_FILES = [
    (re.compile(r'(?:^|[/\\])cJSON\.c$'), "cjson", "cJSON"),
    (re.compile(r'(?:^|[/\\])xxhash\.c$'), "xxhash", "xxHash"),
    (re.compile(r'(?:^|[/\\])sqlite3\.c$'), "sqlite", "SQLite3"),
    (re.compile(r'(?:^|[/\\])miniz\.c$'), "miniz", "miniz"),
    (re.compile(r'(?:^|[/\\])lz4(?:hc)?\.c$'), "lz4", "LZ4"),
    (re.compile(r'(?:^|[/\\])xmlparse\.c$'), "expat", "Expat"),
    (re.compile(r'(?:^|[/\\])pcre2_compile\.c$'), "pcre2", "PCRE2"),
    (re.compile(r'(?:^|[/\\])(?:deflate|inflate|adler32)\.c$'), "zlib", "zlib"),
    (re.compile(r'(?:^|[/\\])utf8proc\.c$'), "utf8proc", "utf8proc"),
    (re.compile(r'(?:^|[/\\])llhttp\.c$'), "llhttp", "llhttp"),
    (re.compile(r'(?:^|[/\\])http_parser\.c$'), "http", "http_parser"),
    (re.compile(r'(?:^|[/\\])picohttpparser\.c$'), "picohttpparser", "picohttpparser"),
    (re.compile(r'(?:^|[/\\])stb_image(?:_write)?\.h$'), "stb", "stb"),
    (re.compile(r'(?:^|[/\\])nlohmann/json\.hpp$|^json\.hpp$'), "nlohmann-json", "nlohmann/json"),
    (re.compile(r'(?:^|[/\\])zstd_decompress\.c$'), "zstd", "zstd"),
    (re.compile(r'(?:^|[/\\])bzlib\.c$'), "bzip2", "bzip2"),
    (re.compile(r'(?:^|[/\\])nghttp2_session\.c$'), "nghttp2", "nghttp2"),
    (re.compile(r'(?:^|[/\\])ares_init\.c$'), "c-ares", "c-ares"),
    (re.compile(r'(?:^|[/\\])glad\.c$'), "glad", "glad"),
    (re.compile(r'(?:^|[/\\])imgui\.cpp$'), "imgui", "Dear ImGui"),
    (re.compile(r'(?:^|[/\\])gtest-all\.cc$'), "googletest", "GoogleTest"),
    (re.compile(r'(?:^|[/\\])catch_amalgamated\.cpp$'), "catch2", "Catch2"),
    (re.compile(r'(?:^|[/\\])yyjson\.c$'), "yyjson", "yyjson"),
    (re.compile(r'(?:^|[/\\])pugixml\.cpp$'), "pugixml", "pugixml"),
    (re.compile(r'(?:^|[/\\])tinyxml2\.cpp$'), "tinyxml2", "tinyxml2"),
]

# ===========================================================================
# EXPLICIT REVIEWED EXEMPTIONS (Every new port MUST have 0 exemptions!)
# Stale exemptions cause hard test failure.
# ===========================================================================

# 1. Tracked legacy units currently > 5 source files (backlog to split further, or
#    explicitly justified tightly-coupled units). Keys:
#      - "<rel_path>" for explicit `sources = {...}` tables in build.lua / _common.lua
#      - "<rel_path>#<atom>" for keyed SOURCE_MAP atoms inside `_common.lua`
EXEMPT_OVER_5_FILES = {
    # Legacy explicit `sources = {...}` backlog
    "ports/7zip--ip7zip/c-lz/build.lua": "Legacy 7-zip C LZ core (7 files; tracked for <=5 split).",
    "ports/7zip--ip7zip/c-lzma2/build.lua": "Legacy 7-zip LZMA2 decoder/encoder (7 files; tracked for <=5 split).",
    "ports/7zip--ip7zip/c-ppmd/build.lua": "Legacy 7-zip PPMd C core (6 files; tracked for <=5 split).",
    "ports/7zip--ip7zip/c-sha256/build.lua": "Legacy 7-zip SHA-256 + HW SIMD variants (6 files; tracked for <=5 split).",
    "ports/7zip--ip7zip/codec-bcj/build.lua": "Legacy 7-zip BCJ filter codecs (8 files; tracked for <=5 split).",
    "ports/7zip--ip7zip/codec-deflate/build.lua": "Legacy 7-zip Deflate/Deflate64 codec (8 files; tracked for <=5 split).",
    "ports/7zip--ip7zip/codec-lzma/build.lua": "Legacy 7-zip LZMA C++ codec wrapper (7 files; tracked for <=5 split).",
    "ports/cld2--cld2owners/build.lua": "Legacy monolithic cld2 build.lua (24 files; tracked for atomization).",
    "ports/coreutils--gnu/_common.lua": "Legacy GNU gnulib shared base table in _common.lua (154 files; tracked for gnulib split).",
    "ports/libwebsockets--warmcat/core-net/build.lua": "Legacy lws core-net unit (22 files; tracked for <=5 split).",
    "ports/libwebsockets--warmcat/core/build.lua": "Legacy lws core unit (17 files; tracked for <=5 split).",
    "ports/libwebsockets--warmcat/tls-openssl/build.lua": "Legacy lws tls-openssl unit (11 files; tracked for <=5 split).",
    "ports/libwebsockets--warmcat/ws/build.lua": "Legacy lws ws role unit (6 files; tracked for <=5 split).",
    "ports/openocd/_common.lua": "Legacy openocd shared helper table (22 files; tracked for <=5 split).",
    "ports/openssh--openssh/crypto-kex/build.lua": "Legacy OpenSSH crypto+kex unit (46 files; tracked for <=5 split).",
    "ports/openssh--openssh/openbsd-compat/build.lua": "Legacy OpenSSH openbsd-compat shim (82 files; tracked for <=5 split).",
    "ports/openssh--openssh/protocol/build.lua": "Legacy OpenSSH protocol unit (13 files; tracked for <=5 split).",
    "ports/openssh--openssh/ssh/build.lua": "Legacy OpenSSH ssh client unit (7 files; tracked for <=5 split).",
    "ports/openssh--openssh/sshbuf/build.lua": "Legacy OpenSSH sshbuf unit (28 files; tracked for <=5 split).",
    "ports/patch--gnu/_common.lua": "Legacy GNU patch gnulib base table (60 files; tracked for gnulib split).",
    "ports/pcre2--pcre2project/compile/build.lua": "Legacy PCRE2 compile+jit+tables unit (18 files; tracked for <=5 split).",
    "ports/xz--tukaani-project/common/build.lua": "Legacy liblzma common core (9 files; tracked for <=5 split).",
    "ports/zstd--facebook/entropy/build.lua": "Legacy zstd FSE+Huffman entropy unit (6 files; tracked for <=5 split).",
    "sys-ports/util-linux/libblkid/build.lua": "Legacy util-linux libblkid (16 files; tracked for <=5 split & xxhash unvendoring).",
    "sys-ports/util-linux/libfdisk/build.lua": "Legacy util-linux libfdisk (13 files; tracked for <=5 split).",
    "sys-ports/util-linux/libmount/build.lua": "Legacy util-linux libmount (15 files; tracked for <=5 split).",
    "sys-ports/util-linux/libsmartcols/build.lua": "Legacy util-linux libsmartcols (7 files; tracked for <=5 split).",
    "sys-ports/wayland--freedesktop/server/build.lua": "Legacy wayland-server unit (6 files; tracked for <=5 split).",
    # Legacy SOURCE_MAP atoms > 5 files inside `_common.lua`
    "ports/curl/_common.lua#cfilters": "curl cfilters + platform socket base (20 files; tracked for sub-split).",
    "ports/curl/_common.lua#containers": "curl internal containers (8 files; tracked for sub-split).",
    "ports/curl/_common.lua#curlx": "curl shared curlx utility set (10 files; tracked for sub-split).",
    "ports/curl/_common.lua#proxy": "curl proxy filters (8 files; tracked for sub-split).",
    "ports/curl/_common.lua#transfer": "curl transfer/multi engine (11 files; tracked for sub-split).",
    "ports/curl/_common.lua#urlapi": "curl urlapi + string helpers (7 files; tracked for sub-split).",
    "ports/curl/_common.lua#vauth-basic": "curl basic/cleartext/cram auth (9 files; tracked for sub-split).",
    "ports/curl/_common.lua#vauth-spnego": "curl spnego/gss/sspi auth (8 files; tracked for sub-split).",
    "ports/curl/_common.lua#vdns": "curl DNS resolver backends (9 files; tracked for sub-split).",
    "ports/curl/_common.lua#vtls": "curl TLS abstraction + backends (8 files; tracked for sub-split).",
    "ports/libarchive/_common.lua#base": "libarchive base core (16 files; tracked for sub-split).",
    "ports/libarchive/_common.lua#disk": "libarchive disk I/O (9 files; tracked for sub-split).",
    "ports/libarchive/_common.lua#entry": "libarchive entry metadata (8 files; tracked for sub-split).",
    "ports/libarchive/_common.lua#io": "libarchive read/write I/O core (21 files; tracked for sub-split).",
    "ports/libssh2/_common.lua#crypto-openssl": "libssh2 OpenSSL crypto backend (9 files; tracked for sub-split).",
    "ports/libssh2/_common.lua#transport": "libssh2 SSH transport core (9 files; tracked for sub-split).",
    "ports/nghttp2/_common.lua#frame": "nghttp2 HTTP/2 frame codec (9 files; tracked for sub-split).",
    "ports/nghttp2/_common.lua#hpack": "nghttp2 HPACK header compression (7 files; tracked for sub-split).",
    "ports/nghttp2/_common.lua#session": "nghttp2 HTTP/2 session state machine (11 files; tracked for sub-split).",
}

# 2. Explicitly reviewed non-duplicate / distinct-major-API groups
EXEMPT_DUPLICATE_GROUPS = {
    "repo:github:ada-url/ada": "servo-url--ada-url is a distinct Rust/C-ABI benchmark competitor hosted under ada-url/ada homepage; not a duplicate of C++ ada--ada-url.",
    "repo:github:ggml-org/llama.cpp": "ports/suites is a meta-suite collection referencing llama-cpp--ggml-org, not a duplicate library port.",
    "repo:github:libsdl-org/sdl": "SDL2 (2.x) and SDL3 (3.x) are incompatible upstream major APIs/ABIs that coexist in downstream projects (tracked: evaluate unifying under multi-version or keep separate).",
    "repo:github:protocolbuffers/protobuf": "utf8-range--protocolbuffers extracts standalone utf8_range from protobuf monorepo (tracked: fold into ports/protobuf--protocolbuffers/utf8-range).",
    "subport_repo:github:protocolbuffers/protobuf": "protobuf subports and utf8-range--protocolbuffers share the protobuf monorepo (tracked: fold utf8-range into protobuf).",
    "hp:cairographics.org": "cairo and pixman are distinct upstream libraries sharing the cairographics.org project website.",
    "hp:dlang.org": "ports/dlang wraps LDC2+DUB toolchain while ports/dmd--dlang builds the reference DMD compiler.",
    "hp:icu.unicode.org": "ports/icu-data ships relocatable ICU data tables while ports/icu4c--unicode-org builds ICU C/C++ libraries.",
    "hp:rocm.docs.amd.com": "ports/rocm--amd provides ROCm userspace HIP/headers while sys-ports/amdgpu-driver is the host_provided kernel driver boundary.",
}

# 3. Reviewed vendoring findings (distinguishing legitimate upstream internal paths vs tracked unvendoring backlog)
EXEMPT_VENDORING = {
    # Legitimate upstream internal subdirectories inside monorepos (NOT un-portified 3rd-party copies)
    "ports/boringssl--google/crypto/features.yaml": "Upstream BoringSSL formal-verified Fiat-Crypto generated headers (third_party/fiat) integral to BoringSSL.",
    "ports/chromium/blink/css/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/dom/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/editing/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/fetch/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/fonts/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/frame/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/graphics/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/heap/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/html/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/indexeddb/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/layout/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/media/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/network/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/paint/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/svg/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/webaudio/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/webgl/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/webgpu/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/webrtc/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/blink/wtf/build.lua": "Upstream Chromium layout puts Blink itself under third_party/blink.",
    "ports/chromium/crashpad/build.lua": "Upstream Crashpad internal mini_chromium & lss syscall headers (tracked: evaluate standalone ports).",
    "ports/mbedtls--mbed-tls/_common.lua": "Upstream MbedTLS internal 3rdparty/{everest,p256-m} crypto primitives.",
    "ports/mbedtls--mbed-tls/crypto/features.yaml": "Upstream MbedTLS internal 3rdparty/{everest,p256-m} extract_paths.",
    "ports/rust-crates-vendor--gcpkg/build.lua": "Offline Cargo crate vendor bundle port (purpose IS Cargo vendor mirror).",
    "ports/utf8-range--protocolbuffers/features.yaml": "Extracts utf8_range itself from protobuf's third_party/utf8_range subdir.",
}


def read_text(p: Path) -> str:
    try:
        return p.read_text(encoding="utf-8", errors="replace")
    except Exception:
        return ""


def strip_lua_comments(text: str) -> str:
    # Remove Lua long comments --[[ ... ]] and line comments -- ...
    text = re.sub(r'--\[(=*)\[.*?\]\1\]', '', text, flags=re.S)
    text = re.sub(r'--[^\n]*', '', text)
    return text


def strip_yaml_comments(text: str) -> str:
    return re.sub(r'(?m)^\s*#[^\n]*$', '', text)


def parse_yaml_shallow(text: str) -> dict:
    out = {}
    for line in text.splitlines():
        if not line or line[0].isspace() or line.startswith("#"):
            continue
        m = re.match(r'^([A-Za-z0-9_]+)\s*:\s*(.*)$', line)
        if m:
            out[m.group(1)] = m.group(2).strip().strip("'\"")
    return out


def norm_homepage(url: str) -> str:
    if not url:
        return ""
    u = url.strip().lower()
    u = re.sub(r'^https?://', '', u)
    u = re.sub(r'^www\.', '', u)
    return u.rstrip('/')


def extract_git_repo(text: str) -> str:
    m = GITHUB_REPO_RE.search(text)
    if m:
        owner, repo = m.group(1).lower(), re.sub(r'\.git$', '', m.group(2).lower())
        if repo not in ("releases", "archive", "tar.gz", "zip", "tags", "blob", "tree"):
            return f"github:{owner}/{repo}"
    m2 = GITLAB_REPO_RE.search(text)
    if m2:
        return f"gitlab:{re.sub(r'\.git$', '', m2.group(1).lower())}"
    return ""


def analyze_lua_sources(text: str) -> dict:
    clean = strip_lua_comments(text)
    allow_over_5 = bool(re.search(r'allow_over_5_sources\s*=\s*true', clean))
    max_list = 0
    lists = []
    for pat in (
        r'\bsources\s*=\s*\{([^{}]*)\}',
        r'\b(?:local\s+)?[A-Za-z0-9_]*(?:SOURCES|SRCS|FILES|UNITS|OBJS)[A-Za-z0-9_]*\s*=\s*\{([^{}]*)\}',
    ):
        for m in re.finditer(pat, clean, re.S | re.I):
            items = SRC_EXT_RE.findall(m.group(1))
            if items:
                lists.append(items)
                if len(items) > max_list:
                    max_list = len(items)

    # Also check keyed SOURCE_MAP tables: ["foo.c"] = "atom_name"
    map_hits = SOURCE_MAP_RE.findall(clean)
    map_counts = Counter(atom for _, atom in map_hits if not atom.startswith("_"))

    has_dynamic_glob = bool(re.search(
        r'(?:collect_sources|glob_sources|fs\.glob|find_sources|walk_sources)\s*\(',
        clean,
    ))
    return {
        "max_source_list": max_list,
        "sample_sources": lists[0][:6] if lists else [],
        "allow_over_5": allow_over_5,
        "map_counts": dict(map_counts),
        "has_dynamic_glob": has_dynamic_glob,
    }


def scan_repo() -> dict:
    families = []
    over_5_hits = {}          # key -> details dict
    common_lua_all = []
    vendoring_hits = {}       # rel_file -> details dict
    repo_to_families = defaultdict(list)
    homepage_to_families = defaultdict(list)
    subport_repo_hits = []    # (subport_id, git_repo)

    family_dirs = []
    for root_name in ("ports", "sys-ports"):
        root = REPO / root_name
        if not root.is_dir():
            continue
        for entry in sorted(root.iterdir()):
            if entry.is_dir() and not entry.name.startswith("."):
                family_dirs.append((root_name, entry))

    for root_name, fdir in family_dirs:
        fam_id = f"{root_name}/{fdir.name}"
        subports = []
        all_yaml_texts = []
        top_yaml_path = fdir / "features.yaml"
        top_yaml_text = read_text(top_yaml_path) if top_yaml_path.is_file() else ""
        top_meta = parse_yaml_shallow(top_yaml_text)
        all_yaml_texts.append(top_yaml_text)

        for dirpath, dirnames, filenames in os.walk(fdir):
            dirnames[:] = [d for d in sorted(dirnames) if d not in ("examples", "example", ".git", "__pycache__")]
            dp = Path(dirpath)
            is_subport = (dp != fdir) and ("features.yaml" in filenames)
            if is_subport:
                sub_id = dp.relative_to(REPO).as_posix()
                subports.append(sub_id)
                sy = read_text(dp / "features.yaml")
                all_yaml_texts.append(sy)
                srepo = extract_git_repo(sy)
                if srepo:
                    subport_repo_hits.append((fam_id, sub_id, srepo))

            # --- Check _common.lua ---
            if "_common.lua" in filenames:
                cp = dp / "_common.lua"
                ctext = read_text(cp)
                rel_cp = cp.relative_to(REPO).as_posix()
                common_lua_all.append({
                    "file": rel_cp,
                    "family": fam_id,
                    "lines": len(ctext.splitlines()),
                })
                cinfo = analyze_lua_sources(ctext)
                if cinfo["max_source_list"] > 5 and not cinfo["allow_over_5"]:
                    over_5_hits[rel_cp] = {
                        "count": cinfo["max_source_list"],
                        "kind": "explicit_list",
                        "family": fam_id,
                        "sample": cinfo["sample_sources"],
                    }
                for atom, cnt in sorted(cinfo["map_counts"].items()):
                    if cnt > 5 and not cinfo["allow_over_5"]:
                        over_5_hits[f"{rel_cp}#{atom}"] = {
                            "count": cnt,
                            "kind": "source_map_atom",
                            "family": fam_id,
                            "atom": atom,
                        }

            # --- Check build.lua ---
            if "build.lua" in filenames:
                bp = dp / "build.lua"
                btext = read_text(bp)
                rel_bp = bp.relative_to(REPO).as_posix()
                yt = read_text(dp / "features.yaml") if "features.yaml" in filenames else ""
                yaml_allow = bool(re.search(r'^\s*allow_over_5_sources\s*:\s*true\b', yt, re.M))
                binfo = analyze_lua_sources(btext)
                if binfo["max_source_list"] > 5 and not (binfo["allow_over_5"] or yaml_allow):
                    over_5_hits[rel_bp] = {
                        "count": binfo["max_source_list"],
                        "kind": "explicit_list",
                        "family": fam_id,
                        "sample": binfo["sample_sources"],
                    }

            # --- Check Vendored 3rd-party code ---
            for fname in ("build.lua", "_common.lua", "features.yaml"):
                if fname not in filenames:
                    continue
                fp = dp / fname
                raw = read_text(fp)
                clean = strip_lua_comments(raw) if fname.endswith(".lua") else strip_yaml_comments(raw)
                rel_fp = fp.relative_to(REPO).as_posix()

                vdirs = set()
                for m in VENDOR_DIR_RE.finditer(clean):
                    s = m.group(1)
                    if "http://" in s or "https://" in s:
                        continue
                    # Extract vendor_root/subdir
                    m2 = re.search(r'(?:^|[/\\])(third_party|3rdparty|3rd_party|thirdparty|vendor|vendored|bundled|extern|subprojects|extlibs|3rd-party)/([^/\\\s"\']+)', s, re.I)
                    if m2:
                        sub = m2.group(2)
                        if sub.lower() in ("test", "tests", "testdata", "doc", "docs", "license", "licenses"):
                            continue
                        vdirs.add(f"{m2.group(1).lower()}/{sub}")

                vflags = sorted(set(VENDOR_FLAG_ON_RE.findall(clean)))

                vfiles = set()
                if fname.endswith(".lua"):
                    fam_low = fdir.name.lower()
                    for qm in re.finditer(r'["\']([^"\'\n]+)["\']', clean):
                        qval = qm.group(1)
                        for pat, canon, friendly in ICONIC_VENDORED_FILES:
                            if canon in fam_low or fam_low.startswith(canon):
                                continue
                            if pat.search(qval):
                                if re.search(r'dep_include|ctx\.dep\(["\'][^"\']*' + re.escape(canon), clean, re.I):
                                    continue
                                vfiles.add(f"{friendly}:{qval}")

                if vdirs or vflags or vfiles:
                    vendoring_hits[rel_fp] = {
                        "family": fam_id,
                        "vendor_dirs": sorted(vdirs),
                        "vendor_flags": vflags,
                        "iconic_3p_files": sorted(vfiles),
                    }

        combined_yaml = "\n".join(all_yaml_texts)
        default_mode = top_meta.get("default_mode", "")
        has_source_mode = bool(re.search(r'^\s{2}source\s*:', top_yaml_text, re.M))
        is_header_only = bool(re.search(r'header[- ]only', top_yaml_text, re.I)) or (
            top_meta.get("exports_link_artifacts", "").lower() == "false"
            and "header" in top_meta.get("description", "").lower()
        )
        is_external_only = (default_mode in ("external", "binary")) and not has_source_mode
        is_non_c = bool(re.search(
            r'plugins/systems/(?:cargo|go|python|pip|npm|node|dotnet|maven|gradle|zig|swift|haskell|opam|ruby|perl)',
            combined_yaml,
        ))
        if len(subports) >= 10:
            category = "well_atomized_ge10"
        elif is_external_only:
            category = "external_or_binary_only"
        elif is_header_only and len(subports) == 0:
            category = "header_only"
        elif is_non_c and len(subports) == 0:
            category = "non_c_ecosystem"
        elif len(subports) > 0:
            category = "partial_atomization_lt10"
        else:
            category = "monolithic_zero_subports"

        git_repo = extract_git_repo(top_yaml_text) or extract_git_repo(combined_yaml)
        hp = norm_homepage(top_meta.get("homepage", ""))

        families.append({
            "family": fam_id,
            "subport_count": len(subports),
            "category": category,
            "default_mode": default_mode,
            "version": top_meta.get("version", ""),
            "git_repo": git_repo,
            "homepage": top_meta.get("homepage", ""),
        })
        if git_repo:
            repo_to_families[git_repo].append(fam_id)
        if hp and hp.split("/")[0] not in GENERIC_HOMEPAGES:
            homepage_to_families[hp].append(fam_id)

    # Check subport-vs-other-top-level-family GitHub repo collisions!
    top_repo_owner = {f["git_repo"]: f["family"] for f in families if f["git_repo"]}
    dup_groups = {}
    for repo_key, fams in sorted(repo_to_families.items()):
        if len(fams) > 1:
            dup_groups[f"repo:{repo_key}"] = sorted(fams)
    for fam_id, sub_id, srepo in subport_repo_hits:
        if fam_id == "ports/suites":
            continue
        other = top_repo_owner.get(srepo)
        if other and other != fam_id:
            dup_groups[f"subport_repo:{srepo}"] = sorted({other, sub_id})

    repo_fam_sets = {tuple(v) for v in dup_groups.values()}
    for hp, fams in sorted(homepage_to_families.items()):
        if len(fams) > 1 and tuple(sorted(fams)) not in repo_fam_sets:
            dup_groups[f"hp:{hp}"] = sorted(fams)

    sub_map = {f["family"]: f["subport_count"] for f in families}
    for r in common_lua_all:
        r["subport_count"] = sub_map.get(r["family"], 0)
    common_lua_all.sort(key=lambda x: (x["lines"], x["file"]))
    common_under_500 = [r for r in common_lua_all if r["lines"] < 500]

    lt10 = [f for f in families if f["subport_count"] < 10]
    ge10 = [f for f in families if f["subport_count"] >= 10]
    cat_counts = Counter(f["category"] for f in lt10)

    # --- Gate 6: Fake numbered bucket (-1..-9) & trashcan (-misc/-other) subport dirs ---
    FAKE_BUCKET_RE = re.compile(r'-(?:[1-9]|1[0-9])$')
    REAL_NUM_SUFFIX = {"pcre2-8", "pcre2-16", "pcre2-32", "libusb-1.0", "x86-32", "x86-64", "target-nds32-v3", "sha1", "sha2", "sha3", "asn1", "http2", "http3", "tls1", "pkcs7", "pkcs12"}
    TRASHCAN_RE = re.compile(r'(?:^|-)(?:misc|other)$')
    fake_bucket_dirs = []
    for root_name in ("ports", "sys-ports"):
        rpath = REPO / root_name
        if not rpath.is_dir():
            continue
        for fy in rpath.rglob("features.yaml"):
            rel_dir = str(fy.parent.relative_to(REPO)).replace("\\", "/")
            parts = rel_dir.split("/")
            if len(parts) < 3 or "examples" in parts:
                continue
            leaf = parts[-1]
            if leaf not in REAL_NUM_SUFFIX and (FAKE_BUCKET_RE.search(leaf) or TRASHCAN_RE.search(leaf)):
                fake_bucket_dirs.append(rel_dir)
    fake_bucket_dirs.sort()

    return {
        "summary": {
            "total_families": len(families),
            "families_ge10_subports": len(ge10),
            "families_lt10_subports": len(lt10),
            "lt10_by_category": dict(sorted(cat_counts.items())),
            "over_5_source_units": len(over_5_hits),
            "total_common_lua": len(common_lua_all),
            "common_lua_under_500_lines": len(common_under_500),
            "duplicate_groups": len(dup_groups),
            "vendoring_file_hits": len(vendoring_hits),
            "fake_bucket_dirs": len(fake_bucket_dirs),
        },
        "over_5_hits": over_5_hits,
        "duplicate_groups": dup_groups,
        "vendoring_hits": vendoring_hits,
        "fake_bucket_dirs": fake_bucket_dirs,
        "families_ge10": ge10,
        "families_lt10": lt10,
        "common_lua_all": common_lua_all,
        "common_lua_under_500": common_under_500,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="gcpkg repo-wide atomicity & port-hygiene test gate")
    ap.add_argument("--json", help="Write full audit JSON report to path")
    ap.add_argument("--strict-lt10", action="store_true", help="Hard-fail if any family has < 10 subports")
    ap.add_argument("--strict-common", action="store_true", help="Hard-fail if any _common.lua has < 500 lines")
    args = ap.parse_args()

    res = scan_repo()
    if args.json:
        p = Path(args.json)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(res, indent=2, ensure_ascii=False), encoding="utf-8")

    failures = []

    # --- Gate 1: > 5 source files ---
    unexempt_over5 = sorted(set(res["over_5_hits"].keys()) - set(EXEMPT_OVER_5_FILES.keys()))
    stale_over5 = sorted(set(EXEMPT_OVER_5_FILES.keys()) - set(res["over_5_hits"].keys()))
    if unexempt_over5:
        failures.append(f"[E_ATOMIC_OVER_5_SOURCES] {len(unexempt_over5)} unexempted atomic unit(s) process > 5 source files:")
        for k in unexempt_over5:
            h = res["over_5_hits"][k]
            failures.append(f"  - {k} ({h['count']} sources, kind={h['kind']})")
    if stale_over5:
        failures.append(f"[E_STALE_OVER5_EXEMPTION] {len(stale_over5)} stale exemption(s) in EXEMPT_OVER_5_FILES:")
        for k in stale_over5:
            failures.append(f"  - {k}")

    # --- Gate 2: Near-duplicate ports ---
    unexempt_dups = sorted(set(res["duplicate_groups"].keys()) - set(EXEMPT_DUPLICATE_GROUPS.keys()))
    stale_dups = sorted(set(EXEMPT_DUPLICATE_GROUPS.keys()) - set(res["duplicate_groups"].keys()))
    if unexempt_dups:
        failures.append(f"[E_DUPLICATE_PORT] {len(unexempt_dups)} unexempted near-duplicate port group(s):")
        for k in unexempt_dups:
            failures.append(f"  - {k}: {res['duplicate_groups'][k]}")
    if stale_dups:
        failures.append(f"[E_STALE_DUP_EXEMPTION] {len(stale_dups)} stale exemption(s) in EXEMPT_DUPLICATE_GROUPS:")
        for k in stale_dups:
            failures.append(f"  - {k}")

    # --- Gate 3: Vendored third-party libraries ---
    unexempt_vendor = sorted(set(res["vendoring_hits"].keys()) - set(EXEMPT_VENDORING.keys()))
    stale_vendor = sorted(set(EXEMPT_VENDORING.keys()) - set(res["vendoring_hits"].keys()))
    if unexempt_vendor:
        failures.append(f"[E_VENDORED_THIRD_PARTY] {len(unexempt_vendor)} unexempted vendored 3rd-party hit(s):")
        for k in unexempt_vendor:
            h = res["vendoring_hits"][k]
            failures.append(f"  - {k}: dirs={h['vendor_dirs']} flags={h['vendor_flags']} 3p={h['iconic_3p_files']}")
    if stale_vendor:
        failures.append(f"[E_STALE_VENDOR_EXEMPTION] {len(stale_vendor)} stale exemption(s) in EXEMPT_VENDORING:")
        for k in stale_vendor:
            failures.append(f"  - {k}")

    # --- Gate 6: Fake numbered bucket (-1..-9) / trashcan (-misc/-other) dirs ---
    if res["fake_bucket_dirs"]:
        failures.append(f"[E_ATOMIC_FAKE_BUCKET_DIR] {len(res['fake_bucket_dirs'])} fake numbered bucket / trashcan subport dir(s):")
        for d in res["fake_bucket_dirs"][:30]:
            failures.append(f"  - {d}")

    # --- Optional strict modes for Gates 4 & 5 ---
    if args.strict_lt10 and res["summary"]["families_lt10_subports"] > 0:
        failures.append(f"[E_FAMILY_LT_10_SUBPORTS] {res['summary']['families_lt10_subports']} families have < 10 sub-ports.")
    if args.strict_common and res["summary"]["common_lua_under_500_lines"] > 0:
        failures.append(f"[E_COMMON_LUA_LT_500] {res['summary']['common_lua_under_500_lines']} _common.lua files have < 500 lines.")

    s = res["summary"]
    print("=== gcpkg Repo-Wide Atomicity & Port-Hygiene Audit Gate ===")
    print(f"  Port families scanned        : {s['total_families']} (>=10 subports: {s['families_ge10_subports']}, <10 subports: {s['families_lt10_subports']})")
    print(f"  <10 subports breakdown       : {s['lt10_by_category']}")
    print(f"  _common.lua scanned          : {s['total_common_lua']} (<500 lines: {s['common_lua_under_500_lines']}, >=500 lines: {s['total_common_lua'] - s['common_lua_under_500_lines']})")
    print(f"  >5 source-file units         : {s['over_5_source_units']} tracked / {len(unexempt_over5)} unexempted / {len(stale_over5)} stale")
    print(f"  Near-duplicate port groups   : {s['duplicate_groups']} reviewed / {len(unexempt_dups)} unexempted / {len(stale_dups)} stale")
    print(f"  Vendored 3rd-party file hits : {s['vendoring_file_hits']} reviewed / {len(unexempt_vendor)} unexempted / {len(stale_vendor)} stale")
    print(f"  Fake bucket/trashcan dirs    : {s['fake_bucket_dirs']}")

    if failures:
        print("\nAUDIT FAILED:")
        for line in failures:
            print(line)
        return 1

    print("AUDIT PASSED (0 unexempted >5-file atoms, 0 unexempted duplicates, 0 unexempted 3rd-party vendoring, 0 stale exemptions).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
