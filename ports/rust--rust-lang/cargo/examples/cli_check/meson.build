project('rust_cargo_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('rust-cargo', required: false),
]
executable('rust_cargo_cli_check', ['main.c'], dependencies: deps, install: true)
