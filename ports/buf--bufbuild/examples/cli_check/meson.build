project('buf_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('buf', required: false),
]
executable('buf_cli_check', ['main.c'], dependencies: deps, install: true)
