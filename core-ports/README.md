# gcpkg Core Ports (`core-ports/`)

`core-ports/` is a sibling port root alongside `ports/`. Both directories share
the same unified port namespace and can reference each other freely (`ports/`
packages depend on `systems/*`, `channels/*`, `triplets/*`, `toolchains/*`, and
`system-lib/*`; while `core-ports/` ports can reference libraries in `ports/`).

Every plugin port is **self-describing** via its own `features.yaml` +
`plugin.lua` (zero central orphan YAML registries) and dynamically activates
onto the 17-file pure microkernel (`lua/`) through `gcpkg.bus` and
`gcpkg.providers`.

`core-ports/` is organized into **7 clean top-level categories**:

- `platforms/` — 4 OS platform adapters (`linux`, `macos`, `windows`, `freebsd`)
  providing path semantics, binary format inspection (`elf.lua`), process/script
  generation, and platform-specific environment rules.
- `plugins/` — 6 core engine capability plugins (`c-toolchain`, `proxy`,
  `recipe-engine`, `relocate`, `source-acquire`, `workspace`) implementing
  compiler/ABI axes, proxy env assembly, port recipe/install engine, 4-tier
  relocation & migration, pluggable download/extract acquisition, and project /
  multi-repo workspace orchestration.
- `channels/` — 22 install, discovery, and remote transfer channel plugins
  (`apt`, `dnf`, `winget`, `brew`, `pacman`, `apk`, `zypper`, `nix`, `pkg`,
  `scoop`, `choco`, `macports`, `system`, `pkgconfig`, `vcpkg`, `conan`,
  `github`, `git`, `url`, `local`, `ssh`, ...).
- `systems/` — 18 build-system adapter plugins (cold-start roots `cc`, `make`,
  `autotools`, `external`, plus `cmake`, `meson`, `gn`, `cargo`, `zig`, `go`,
  `npm`, `python`, `cabal`, `dune`, `dub`, `fpm`, `asdf`, `auto`). Build-tool
  bundling lives directly on `systems/*` (with `[rules_only]` for bootstrap
  cycle safety).
- `triplets/` — 10 target platform / ABI triplet plugins (`native`,
  `x64-linux-clang`, `x64-linux-musl-clang`, `arm64-linux-clang`, ...).
- `toolchains/` — 376 core build tools, compilers, linkers, assemblers,
  archivers, downloaders, codegens, and language toolchains (`llvm-project`,
  `gcc--gnu`, `cmake--kitware`, `meson--mesonbuild`, `ninja--ninja-build`,
  `tar--gnu`, `curl--curl`, `git--git`, `patchelf--nixos`, `pkgconf`,
  `rust--rust-lang`, `zig--ziglang`, `python`, `golang`, ...).
- `system-lib/` — 195 OS / kernel / POSIX / hardware interface libraries
  (`numactl`, `systemd`, `dbus--freedesktop`, `liburing--axboe`, `libbpf`,
  `libfuse`, `libdrm--freedesktop`, `wayland--freedesktop`, `ncurses--gnu`,
  `readline--gnu`, `libffi`, `libunwind`, `util-linux`, `alsa-lib--alsa-project`,
  `libusb`, `pciutils`, `elfutils--sourceware`, `libX11--xorg`, ...).
