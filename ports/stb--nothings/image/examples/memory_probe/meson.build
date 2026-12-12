project('stb_image_memory_probe', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('stb-image'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('stb_image_memory_probe', ['src/main.c'], dependencies: deps, install: true)
