project('keyutils_umbrella_lib_and_cli', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('keyutils', required: false),
]
executable('keyutils_umbrella_lib_and_cli', ['src/main.c'], dependencies: deps, install: true)
