project('esbuild_cli_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('esbuild', required: false),
]
executable('esbuild_cli_check', ['main.c'], dependencies: deps, install: true)
