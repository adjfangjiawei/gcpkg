project('openblas_cblas_dgemm', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('openblas', required: false),
]
executable('openblas_cblas_dgemm', ['main.c'], dependencies: deps, install: true)
