project('patch_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('patch', required: false),
]
executable('patch_cli_check', ['main.c'], dependencies: deps, install: true)
