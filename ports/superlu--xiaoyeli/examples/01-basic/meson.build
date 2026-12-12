project('superlu_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('superlu', required: false),
]
executable('superlu_01_basic', ['src/main.c'], dependencies: deps, install: true)
