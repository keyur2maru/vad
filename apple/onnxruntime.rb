require 'digest'
require 'fileutils'
require 'tmpdir'

# Flutter installs plugins as local pods, so CocoaPods skips prepare_command.
# Fetch the pinned archives at pod resolution time, before file discovery.
module VadAppleRuntime
  VERSION = '1.22.0'.freeze
  URL = "https://github.com/keyur2maru/vad/releases/download/ort-#{VERSION}".freeze
  HASHES = {
    'c' => '90d9de5a139087a6b05a18125d01d01d198820e1731e6f0f11b38749b2ab181f',
    'objc' => '78a5fa4ef21b8e0ba60d89d184dae51c0e7d5af5f7a96a113e730df4fa2e46e2'
  }.freeze

  def self.unpack(kind, expected, tmp)
    name = "pod-archive-onnxruntime-#{kind}-#{VERSION}.zip"
    if ENV['VAD_ORT_ARCHIVE_DIR']
      archive = File.join(ENV.fetch('VAD_ORT_ARCHIVE_DIR'), name)
    else
      archive = File.join(tmp, name)
      ok = system('/usr/bin/curl', '-q', '-fsSL', '--proto', '=https',
                  '--retry', '3', '--connect-timeout', '20', '--max-time', '300',
                  '-o', archive, "#{URL}/#{name}")
      raise "VAD could not download #{name} from #{URL}" unless ok
    end
    unless Digest::SHA256.file(archive).hexdigest == expected
      raise "VAD SHA-256 mismatch for #{name}"
    end
    dest = File.join(tmp, 'payload', kind)
    FileUtils.mkdir_p(dest)
    raise "VAD could not unpack #{name}" unless system('/usr/bin/unzip', '-q', archive, '-d', dest)
  end

  CONTENT_SHA256 = 'f40af738201ca2b139e162852048970393547c2df1512e3d1b7f0bb299af5240'.freeze

  # Revalidate cached sources as well as the downloaded archives. Include
  # relative paths and symlink destinations, not ownership or timestamps.
  def self.fingerprint(root)
    hash = Digest::SHA256.new
    Dir.glob(File.join(root, '**', '*')).sort.each do |file|
      next if File.directory?(file) && !File.symlink?(file)
      hash << file.delete_prefix(root + '/') << "\0"
      hash << (File.symlink?(file) ? File.readlink(file) : Digest::SHA256.file(file).hexdigest) << "\0"
    end
    hash.hexdigest
  end

  def self.install(dir)
    root = File.join(dir, 'Frameworks')
    dest = File.join(root, "ort-#{VERSION}")
    FileUtils.mkdir_p(root)
    File.open(File.join(root, '.vad.lock'), 'w') do |lock|
      lock.flock(File::LOCK_EX)
      return if File.directory?(dest) && fingerprint(dest) == CONTENT_SHA256
      Dir.mktmpdir('install-', root) do |tmp|
        HASHES.each { |kind, digest| unpack(kind, digest, tmp) }
        unless fingerprint(File.join(tmp, 'payload')) == CONTENT_SHA256
          raise 'VAD Apple dependencies failed content verification'
        end
        FileUtils.rm_rf(dest)
        File.rename(File.join(tmp, 'payload'), dest)
      end
    end
  end

  def self.configure(spec, dir)
    install(dir)
    base = "Frameworks/ort-#{VERSION}"
    spec.vendored_frameworks = "#{base}/c/onnxruntime.xcframework"
    spec.source_files = "#{base}/objc/objectivec/*.{h,mm}", "#{base}/objc/objectivec/include/*.h"
    spec.public_header_files = "#{base}/objc/objectivec/include/*.h"
    spec.preserve_paths = "#{base}/c/Headers/*.h", "#{base}/*/LICENSE"
    spec.weak_frameworks = 'CoreML'
    spec.libraries = 'c++'
    spec.requires_arc = true
    spec.compiler_flags = '-fobjc-arc-exceptions'
    spec.pod_target_xcconfig = {
      'DEFINES_MODULE' => 'YES',
      'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
      'HEADER_SEARCH_PATHS' => %w[c/Headers objc/objectivec objc/objectivec/include].map { |p| %("${PODS_TARGET_SRCROOT}/#{base}/#{p}") }.join(' ')
    }
    # Keep the entry point visible to Dart FFI in the final app binary.
    spec.user_target_xcconfig = { 'OTHER_LDFLAGS' => '$(inherited) -Wl,-u,_OrtGetApiBase' }
  end
end
