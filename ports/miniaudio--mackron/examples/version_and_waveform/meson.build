project('miniaudio_version_and_waveform', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('miniaudio'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
deps += [cc.find_library('pthread', required: false)]
deps += [cc.find_library('dl', required: false)]
executable('miniaudio_version_and_waveform', ['src/main.c'], dependencies: deps, install: true)
