project('fftw_dft_1d_roundtrip', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('fftw', required: false),
]
executable('fftw_dft_1d_roundtrip', ['src/main.c'], dependencies: deps, install: true)
