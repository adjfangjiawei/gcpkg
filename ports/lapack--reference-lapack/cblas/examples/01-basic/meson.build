project('lapack_cblas_01_basic', 'cpp', default_options: ['cpp_std=c++17'])
deps = [
  dependency('lapack-cblas', required: false),
]
executable('lapack_cblas_01_basic', ['src/main.cpp'], dependencies: deps, install: true)
