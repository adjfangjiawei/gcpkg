project('gsl_lib_linalg_lu', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('gsl-lib', required: false),
]
executable('gsl_lib_linalg_lu', ['src/main.c'], dependencies: deps, install: true)
