project('keyutils_cli_cli_version', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('keyutils-cli', required: false),
]
executable('keyutils_cli_cli_version', ['src/main.c'], dependencies: deps, install: true)
