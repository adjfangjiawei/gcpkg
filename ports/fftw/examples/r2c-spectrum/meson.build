project('fftw_r2c_spectrum', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('fftw', required: false),
]
executable('fftw_r2c_spectrum', ['src/main.c'], dependencies: deps, install: true)
