module spirv_cross

$if macos || linux {
	#flag -I@VMODROOT/include
	#flag @VMODROOT/.vpm-binaries/libspirv_cross.a
} $else {
	#pkgconfig spirv-cross-c-shared
}

#flag macos -lc++
#flag linux -lstdc++ -lm

#include "spirv_cross_c.h"

fn C.spvc_get_version(major &u32, minor &u32, patch &u32)
fn C.spvc_context_create(context &voidptr) int
fn C.spvc_context_destroy(context voidptr)
fn C.spvc_context_get_last_error_string(context voidptr) &char
fn C.spvc_context_parse_spirv(context voidptr, spirv &u32, word_count u64, parsed_ir &voidptr) int
fn C.spvc_context_create_compiler(context voidptr, backend int, parsed_ir voidptr, mode int, compiler &voidptr) int
fn C.spvc_compiler_compile(compiler voidptr, source &&char) int

// Backend is the shading language that SPIR-V translates to.
pub enum Backend {
	glsl = 1
	msl  = 3
}

// version returns the version of the linked SPIRV-Cross C API.
pub fn version() string {
	mut major, mut minor, mut patch := u32(0), u32(0), u32(0)
	C.spvc_get_version(&major, &minor, &patch)
	return '${major}.${minor}.${patch}'
}

// translate translates SPIR-V words to the source of backend, with its default options.
pub fn translate(words []u32, backend Backend) !string {
	mut context := unsafe { nil }
	if C.spvc_context_create(&context) != 0 {
		return error('cannot create a SPIRV-Cross context')
	}
	defer {
		C.spvc_context_destroy(context)
	}
	mut ir := unsafe { nil }
	mut compiler := unsafe { nil }
	mut source := &char(unsafe { nil })
	// SPVC_CAPTURE_MODE_TAKE_OWNERSHIP
	if C.spvc_context_parse_spirv(context, words.data, u64(words.len), &ir) != 0
		|| C.spvc_context_create_compiler(context, int(backend), ir, 1, &compiler) != 0
		|| C.spvc_compiler_compile(compiler, &source) != 0 {
		return error(unsafe { cstring_to_vstring(C.spvc_context_get_last_error_string(context)) })
	}
	return unsafe { cstring_to_vstring(source) }
}
