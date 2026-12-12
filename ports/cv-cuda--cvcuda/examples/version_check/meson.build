project('cv_cuda_version_check', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('cv-cuda', required: false),
]
executable('cv_cuda_version_check', ['main.c'], dependencies: deps, install: true)
