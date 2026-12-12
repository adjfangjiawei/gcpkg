project('file_cli_version_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('file-cli', required: false),
]
executable('file_cli_version_check', ['src/main.c'], dependencies: deps, install: true)
