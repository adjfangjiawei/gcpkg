project('rust_clippy_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('rust-clippy', required: false),
]
executable('rust_clippy_cli_check', ['main.c'], dependencies: deps, install: true)
