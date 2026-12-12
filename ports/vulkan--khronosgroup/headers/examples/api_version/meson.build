project('vulkan_headers_api_version', 'c', default_options: ['c_std=c11'])
deps = [
  dependency('vulkan-headers', required: false),
]
executable('vulkan_headers_api_version', ['main.c'], dependencies: deps, install: true)
