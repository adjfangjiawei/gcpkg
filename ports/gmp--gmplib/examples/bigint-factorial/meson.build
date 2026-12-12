project('gmp_bigint_factorial', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('gmp', required: false),
]
executable('gmp_bigint_factorial', ['src/main.c'], dependencies: deps, install: true)
