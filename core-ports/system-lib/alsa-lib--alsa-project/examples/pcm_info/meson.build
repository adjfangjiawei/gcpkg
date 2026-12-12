project('alsa_lib_pcm_info', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('alsa-lib', required: false),
]
executable('alsa_lib_pcm_info', ['main.c'], dependencies: deps, install: true)
