project('lapack_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('lapack', required: false),
]
executable('lapack_01_basic', ['src/main.c'], dependencies: deps, install: true)
