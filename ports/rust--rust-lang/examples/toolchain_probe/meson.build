project('rust_toolchain_probe', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('rust', required: false),
]
executable('rust_toolchain_probe', ['main.c'], dependencies: deps, install: true)
