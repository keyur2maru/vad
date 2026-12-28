require File.join(File.realpath(__dir__), '..', 'apple', 'onnxruntime.rb')

Pod::Spec.new do |s|
  s.name             = 'vad'
  s.version          = '0.0.9'
  s.summary          = 'VAD is a cross-platform Voice Activity Detection system'
  s.description      = <<-DESC
VAD is a cross-platform Voice Activity Detection system, allowing Flutter applications to seamlessly handle various VAD events using Silero VAD v4/v5 models.
                       DESC
  s.homepage         = 'https://keyur2maru.github.io/vad/'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Keyur Maru' => 'keyur2maru@gmail.com' }

  s.source           = { :path => '.' }
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '13.3'
  s.static_framework = true

  VadAppleRuntime.configure(s, File.realpath(__dir__))
end
