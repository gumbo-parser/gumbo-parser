project(
	'gumbo-parser',
	'c',
	version: '0.14.2',
	default_options: ['c_std=c99', 'default_library=both'],
)

description = 'HTML parser library implemented in C99'

summary({
	'Description': description,
	'License':     'Apache-2.0',
	'Maintainer':  'Grigory Kirillov <me@txgk.in>',
})

fuzz = get_option('fuzz')
afl = get_option('afl')
fuzzing = fuzz or afl

languages = ['c']
if get_option('tests') or get_option('examples')
	add_languages('cpp', native: false)
	languages += 'cpp'
endif

if fuzzing
	foreach lang : languages
		compiler = meson.get_compiler(lang)
		if not compiler.get_id().startswith('clang')
			error('Fuzzing requires clang compiler, got', compiler.get_id())
		endif
		if afl and not compiler.compiles('int main(void) { return __AFL_COMPILER; }')
			error('Fuzzing via AFL++ requires afl wrapper. Try export CC=afl-clang-fast CXX=afl-clang-fast++')
		endif
	endforeach

	add_project_arguments(
		'-fsanitize=' + (fuzz ? 'fuzzer-no-link,' : '') + 'address,undefined',
		'-fno-sanitize-recover=all',
		'-fno-omit-frame-pointer',
		language: languages,
	)
	add_project_link_arguments('-fsanitize=address,undefined', language: languages)
endif

libgumbo = library(
	'gumbo',
	'src/attribute.c',
	'src/char_ref.c',
	'src/char_ref_gperf.c',
	'src/error.c',
	'src/parser.c',
	'src/string_buffer.c',
	'src/string_piece.c',
	'src/tag.c',
	'src/tokenizer.c',
	'src/utf8.c',
	'src/util.c',
	'src/vector.c',
	version: '4.0.2',
	install: true,
	override_options: fuzzing ? ['b_lundef=false'] : [],
)
gumbo_dep = declare_dependency(link_with: libgumbo, include_directories: 'src')

install_headers('src/gumbo.h', 'src/tag_enum.h')
import('pkgconfig').generate(libgumbo, filebase: 'gumbo', name: 'Gumbo', description: description)

if get_option('python')
	if get_option('default_library') == 'static'
		error('Python bindings require the shared library')
	endif

	import('python').find_installation('python3').install_sources(
		'python/gumbo/__init__.py',
		'python/gumbo/gumboc.py',
		'python/gumbo/html5lib_adapter.py',
		'python/gumbo/soup_adapter.py',
		subdir: 'gumbo',
	)
endif

if get_option('tests')
	# The deeply-nested destroy test runs on a fixed-size pthread
	# stack so it doesn't depend on the host's default stack size.
	threads = dependency('threads', required: false)
	have_pthread_stacksize = threads.found() and meson.get_compiler('cpp').links(
		'''
		#include <pthread.h>
		int main(void) {
			pthread_attr_t a;
			pthread_attr_init(&a);
			pthread_attr_setstacksize(&a, 1 << 20);
			return 0;
		}
		''',
		dependencies: threads,
	)

	test_cpp_args = ['-std=c++17']
	if have_pthread_stacksize
		test_cpp_args += '-DHAVE_PTHREAD_ATTR_SETSTACKSIZE'
	endif

	gumbo_test = executable(
		'gumbo_test',
		'tests/attribute.cc',
		'tests/char_ref.cc',
		'tests/parser.cc',
		'tests/string_buffer.cc',
		'tests/string_piece.cc',
		'tests/tag.cc',
		'tests/tree_construction.cc',
		'tests/tokenizer.cc',
		'tests/test_utils.cc',
		'tests/utf8.cc',
		'tests/vector.cc',
		cpp_args: test_cpp_args,
		dependencies: [gumbo_dep, dependency('gtest_main'), threads],
	)
	test('gumbo_test', gumbo_test, workdir: meson.current_source_dir())
endif

if get_option('examples')
	example_src = files(
		'examples/clean_text.cc',
		'examples/find_links.cc',
		'examples/positions_of_class.cc',
		'examples/prettyprint.cc',
		'examples/serialize.cc',
		'examples/get_title.c',
	)

	foreach f : example_src
		example_name = f.full_path().split('/')[-1].split('.')[0]
		executable(example_name, f, c_args: '-D_XOPEN_SOURCE=700', dependencies: gumbo_dep)
	endforeach
endif

if fuzz
	executable('gumbo_fuzz', 'fuzz/fuzz_target.c', link_args: '-fsanitize=fuzzer', dependencies: gumbo_dep)
endif

if afl
	executable('gumbo_afl', 'fuzz/afl_harness.c', dependencies: gumbo_dep)
endif

if get_option('benchmarks')
	if get_option('optimization') in ['0', 'g']
		warning('Benchmarking an unoptimized build, try --buildtype=release')
	endif

	benchmark(
		'gumbo_perf',
		executable('gumbo_perf', 'benchmarks/gumbo_perf.c', dependencies: gumbo_dep),
		args: files(
			'benchmarks/arabic_newspapers.html',
			'benchmarks/baidu.html',
			'benchmarks/bbc.html',
			'benchmarks/google.html',
			'benchmarks/hacker_news.html',
			'benchmarks/html5_spec.html',
			'benchmarks/wikipedia.html',
			'benchmarks/xinhua.html',
			'benchmarks/yahoo.html',
		),
		timeout: 60,
	)
endif
