project('file_umbrella_lib_and_cli', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('file', required: false),
]
executable('file_umbrella_lib_and_cli', ['src/main.c'], dependencies: deps, install: true)
