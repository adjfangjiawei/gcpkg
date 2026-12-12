project('stb_image_resize_resize_rgb', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('stb-image-resize'),
]
cc = meson.get_compiler('c')
deps += [cc.find_library('m', required: false)]
executable('stb_image_resize_resize_rgb', ['src/main.c'], dependencies: deps, install: true)
