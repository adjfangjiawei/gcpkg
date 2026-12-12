project('sokol_fetch_setup_shutdown', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('sokol-fetch'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('pthread', required: false)]
executable('sokol_fetch_setup_shutdown', ['src/main.c'], dependencies: deps, install: true)
