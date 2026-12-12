project('dr_wav_memory_roundtrip', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('dr-wav'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('dr_wav_memory_roundtrip', ['src/main.c'], dependencies: deps, install: true)
