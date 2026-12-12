project('sokol_01_basic', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('sokol'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('pthread', required: false)]
executable('sokol_01_basic', ['src/main.c'], dependencies: deps, install: true)
