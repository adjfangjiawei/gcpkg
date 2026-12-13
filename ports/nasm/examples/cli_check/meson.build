project('nasm_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('nasm', required: false),
]
executable('nasm_cli_check', ['main.c'], dependencies: deps, install: true)
