project('cbindgen_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('cbindgen', required: false),
]
executable('cbindgen_cli_check', ['main.c'], dependencies: deps, install: true)
