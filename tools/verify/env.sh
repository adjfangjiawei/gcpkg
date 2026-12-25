# gcpkg verification helper env (Linux x86_64 harness).
#   source tools/verify/env.sh
# Assumes a built gcpkg at $REPO/build/gcpkg (cmake -S . -B build -G Ninja
# -DCMAKE_BUILD_TYPE=Release && cmake --build build -j) and the Stage-0 deps
# prefix (lua 5.4 + yaml-cpp + pkgconf) installed under /home/user/work/deps
# with /usr/local/bin/{pkg-config,pkgconf} wrapper scripts (plain PATH entries
# outside the store are rejected by E_OUTSIDE_STORE_ACCESS_FORBIDDEN).
REPO=/home/user/gcpkg
G=$REPO/build/bin/gcpkg
export G
export LD_LIBRARY_PATH=/home/user/work/deps/lib:${LD_LIBRARY_PATH:-}

# Overlay copy of plugins+sys-ports+ports (avoids polluting the repo checkout).
OPORTS=/home/user/work/ov
export OPORTS

ov() { rm -rf "$OPORTS"; mkdir -p "$OPORTS";
       cp -r $REPO/plugins $REPO/sys-ports $REPO/ports "$OPORTS/"; }

# Fresh store pinned to the gcc driver chain (default_mode: external = host gcc,
# zero downloads). Use for leaf-atom rebuild verification.
newstore() {
  local S=/home/user/work/s_$1
  rm -rf "$S"; "$G" --store "$S" store init >/dev/null 2>&1
  "$G" --store "$S" --ports "$OPORTS" install plugins/toolchain/drivers/gcc >/dev/null 2>&1
  "$G" --store "$S" --ports "$OPORTS" config provider "@c-driver" plugins/toolchain/drivers/gcc >/dev/null 2>&1
  echo "$S"
}

goi() { "$G" --store "$STORE" --ports "$OPORTS" install "$@"; }

# formal helper: ALWAYS mount the stub root for the legacy dangling references.
PR="$OPORTS:/home/user/work/stubs"
export PR
fm() { "$G" --store "$STORE" --ports "$PR" "$@" --formal-test; }
fm_matrix() { "$G" --store "$STORE" --ports "$PR" install "$1" --formal-test --fault-matrix "${@:2}"; }
