project('brotli_02_no_cli_libs_only', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('brotli', required: false),
]
executable('brotli_02_no_cli_libs_only', ['src/main.c'], dependencies: deps, install: true)
