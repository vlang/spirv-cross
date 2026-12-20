import crypto.sha256
import json2
import os
import runtime

// SPIRV-Cross at commit 476f384e (C API 0.59), with its GLSL and MSL backends, built for its
// C interface.
const name = 'spirv-cross'
const version = '0.59.0'
const release = 'v0.59.0'
const source_url = 'https://codeload.github.com/KhronosGroup/SPIRV-Cross/tar.gz/476f384eb7d9e48613c45179e502a15ab95b6b49'
const source_sha = 'b52b6fcfc45e7fa69b1f06a1362c155473444e2cc09995556b156c53ba6657e3'
const source_dir = 'SPIRV-Cross-476f384eb7d9e48613c45179e502a15ab95b6b49'
const sources = [
	'spirv_cross.cpp',
	'spirv_parser.cpp',
	'spirv_cross_parsed_ir.cpp',
	'spirv_cfg.cpp',
	'spirv_cross_c.cpp',
	'spirv_glsl.cpp',
	'spirv_msl.cpp',
]
// The headers of the C interface, relative to the source directory.
const headers = ['spirv_cross_c.h', 'spirv.h']
const license_file = 'LICENSE'
const library_flags = ['-DSPIRV_CROSS_C_API_GLSL=1', '-DSPIRV_CROSS_C_API_MSL=1']

// prepare returns the extra include directory of the sources: none, they are unmodified.
fn prepare(_ string, _ string) !string {
	return ''
}

fn checked(args []string) !string {
	result := os.exec(args)
	if result.exit_code != 0 { return error('${args.join(' ')}\n${result.output}') }
	return result.output.trim_space()
}

fn fetch(url string, path string, sha string) ! {
	if !os.is_file(path) {
		checked(['curl', '--fail', '--location', '--retry', '3', '--output', path, url])!
	}
	if sha256.sum(os.read_bytes(path)!).hex() != sha { return error('SHA256 mismatch for ${url}') }
}

fn compile_all(commands [][]string) ! {
	mut next := 0
	jobs := runtime.nr_cpus()
	for next < commands.len {
		mut threads := []thread !string{}
		for _ in 0 .. jobs {
			if next >= commands.len { break }
			threads << spawn checked(commands[next])
			next++
		}
		for t in threads {
			t.wait()!
		}
	}
}

// Builds the release archives of the host: both macOS architectures on macOS, the host's
// architecture on Linux. The targets of the other hosts in vpm-binaries.json are kept.
fn main() {
	host := os.user_os()
	if host !in ['macos', 'linux'] { panic('macOS or Linux is required') }
	root := os.dir(os.dir(@FILE))
	dist := os.join_path(root, 'dist')
	work := os.join_path(dist, 'sources')
	os.rmdir_all(work) or {}
	os.mkdir_all(work)!
	archive := os.join_path(dist, '${name}-${version}-source.tar.gz')
	fetch(source_url, archive, source_sha)!
	checked(['tar', '-xzf', archive, '-C', work])!
	source := os.join_path(work, source_dir)
	extra_include := prepare(source, root)!
	for header in headers {
		target := os.join_path(root, 'include', header)
		os.mkdir_all(os.dir(target))!
		os.cp(os.join_path(source, header), target)!
	}
	os.cp(os.join_path(source, license_file), os.join_path(root, 'LICENSE.${name}'))!
	mut options := ['-std=c++17', '-O2', '-DNDEBUG', '-fPIC', '-I' + source]
	if extra_include != '' { options << '-I' + extra_include }
	options << library_flags
	mut sdk := ''
	mut builds := map[string][]string{}
	if host == 'macos' {
		sdk = checked(['xcrun', '--sdk', 'macosx', '--show-sdk-path'])!
		options << ['-mmacosx-version-min=11.0', '-isysroot', sdk]
		builds['macos-arm64'] = ['-arch', 'arm64']
		builds['macos-amd64'] = ['-arch', 'x86_64']
	} else {
		arch := checked(['uname', '-m'])!
		target := match arch {
			'x86_64' { 'linux-amd64' }
			'aarch64', 'arm64' { 'linux-arm64' }
			else { panic('unsupported Linux architecture ${arch}') }
		}
		builds[target] = []string{}
	}
	manifest := os.join_path(root, 'vpm-binaries.json')
	mut targets := map[string][]map[string]string{}
	if text := os.read_file(manifest) {
		previous := json2.decode[map[string]json2.Any](text) or { map[string]json2.Any{} }
		if all := previous['targets'] {
			for target, entries in all.as_map() {
				if target in builds { continue }
				mut kept := []map[string]string{}
				for entry in entries.as_array() {
					mut fields := map[string]string{}
					for key, value in entry.as_map() { fields[key] = value.str() }
					kept << fields
				}
				targets[target] = kept
			}
		}
	}
	for target, target_options in builds {
		objects_dir := os.join_path(dist, '${target}-objects')
		os.rmdir_all(objects_dir) or {}
		os.mkdir_all(objects_dir)!
		mut commands := [][]string{}
		mut objects := []string{}
		for file in sources {
			object := os.join_path(objects_dir, file.replace('/', '_') + '.o')
			commands << ['clang++', ...options, ...target_options, '-c', os.join_path(source, file),
				'-o', object]
			objects << object
		}
		asset := '${name}-${version}-${target}.a'
		output := os.join_path(dist, asset)
		println('Building ${target}: ${sources.len} files with -O2 -DNDEBUG -fPIC')
		compile_all(commands)!
		os.rm(output) or {}
		// Deterministic archives, without member times: Apple's ar reads ZERO_AR_DATE, GNU ar D.
		checked(if host == 'macos' {
			['env', 'ZERO_AR_DATE=1', 'ar', 'rcs', output, ...objects]
		} else {
			['ar', 'rcsD', output, ...objects]
		})!
		sha := sha256.sum(os.read_bytes(output)!).hex()
		targets[target] = [{
			'path':   'lib${name.replace('-', '_')}.a'
			'url':    'https://github.com/vlang/${name}/releases/download/${release}/${asset}'
			'sha256': sha
		}]
		os.write_file(os.join_path(dist, '${target}-build.json'), json2.encode({
			'version':        version
			'source_url':     source_url
			'source_sha256':  source_sha
			'target':         target
			'compiler':       checked(['clang++', '--version'])!
			'sdk':            if sdk == '' { '' } else { checked(['xcrun', '--show-sdk-version'])! }
			'compile_flags':  [...options, ...target_options].join(' ')
			'archive_sha256': sha
		}))!
		os.rmdir_all(objects_dir)!
	}
	os.write_file(manifest, '{"version":1,"targets":' + json2.encode(targets) + '}\n')!
	mut checksums := []string{}
	for _, entries in targets {
		for entry in entries {
			checksums << '${entry['sha256']}  ${entry['url'].all_after_last('/')}'
		}
	}
	os.write_file(os.join_path(dist, 'SHA256SUMS'), checksums.join('\n') + '\n')!
}
