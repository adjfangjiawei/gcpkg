# gcpkg Core Ports (`core-ports/`)

`core-ports/` is a sibling port root alongside `ports/`. Both directories share
the same unified port namespace and can reference each other freely (`ports/`
packages depend on `systems/*`, `channels/*`, `triplets/*`, `toolchains/*`, and
`system-lib/*`; while `core-ports/` ports can reference libraries in `ports/`).

`core-ports/` contains **5 clean top-level categories** — zero mixing with
application libraries or domain suites:

- `channels/` — 19 install & discovery channel plugins (`install-channels.yaml`,
  `_common.lua`, `apt/`, `dnf/`, `winget/`, `brew/`, `system/`, `pkgconfig/`,
  `vcpkg/`, `conan/`, `github/`, ...).
- `systems/` — 17 build-system adapter plugins (`build-systems.yaml`, cold-start
  roots `cc/`, `make/`, `autotools/`, `external/`, plus `cmake/`, `meson/`,
  `gn/`, `cargo/`, `zig/`, `go/`, `npm/`, `python/`, `cabal/`, `dune/`, `dub/`,
  `fpm/`, `asdf/`). Build-tool bundling lives directly on `systems/*` (with
  `[rules_only]` for bootstrap cycle safety), eliminating duplicate build suites.
- `triplets/` — 10 target platform / ABI triplet plugins (`_common.lua`,
  `probes.yaml`, `native/`, `x64-linux-clang/`, `x64-linux-musl-clang/`, ...).
- `toolchains/` — 40 core build tools, compilers, linkers, assemblers, codegens,
  caches, sysroots, and core language toolchains (`llvm-project`, `gcc--gnu`,
  `cmake--kitware`, `meson--mesonbuild`, `ninja--ninja-build`, `autoconf--gnu`,
  `automake--gnu`, `libtool--gnu`, `gmake--gnu`, `m4--gnu`, `pkgconf`,
  `patchelf--nixos`, `rust--rust-lang`, `zig--ziglang`, `python`, `golang`, ...).
- `system-lib/` — 65 OS / kernel / POSIX / hardware interface libraries
  (`numactl`, `systemd`, `dbus--freedesktop`, `liburing--axboe`, `libbpf`,
  `libfuse`, `libdrm--freedesktop`, `wayland--freedesktop`, `ncurses--gnu`,
  `readline--gnu`, `libffi`, `libunwind`, `util-linux`, `alsa-lib--alsa-project`,
  `libusb`, `pciutils`, `elfutils--sourceware`, `libX11--xorg`, ...).

