project('dr_wav_float32_seek', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('dr-wav'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('dr_wav_float32_seek', ['src/main.c'], dependencies: deps, install: true)
