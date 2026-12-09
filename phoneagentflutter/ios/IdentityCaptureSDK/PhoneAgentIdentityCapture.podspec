Pod::Spec.new do |s|
  s.name = 'PhoneAgentIdentityCapture'
  s.version = '1.0.0'
  s.summary = 'Session-scoped Flutter boundary for the pinned identity capture SDK.'
  s.homepage = 'https://example.invalid/phoneagentflutter'
  s.license = { :type => 'Proprietary' }
  s.author = { 'VVTech' => 'https://example.invalid/phoneagentflutter' }
  s.source = { :git => 'https://example.invalid/phoneagentflutter.git' }
  s.platform = :ios, '16.1'
  # SDK binaries are static; keep vendor resource bundles at the app root as required.
  s.static_framework = true
  s.source_files = 'Classes/**/*.{h,m}'
  s.public_header_files = 'Classes/IdentityCapturePlugin.h'
  s.dependency 'Flutter'
  s.dependency 'PhoneAgentCrashDiagnostics'
  s.vendored_frameworks = 'Vendor/*.framework'
  s.resources = 'Vendor/**/*.bundle'
  # Static vendor frameworks are linked into Runner, so their individual
  # privacy manifests need resource bundles to survive application packaging.
  s.resource_bundles = Dir.glob(File.join(__dir__, 'Vendor/*/PrivacyInfo.xcprivacy')).to_h do |path|
    framework = File.basename(File.dirname(path), '.framework')
    ["PhoneAgentIdentityPrivacy_#{framework}", ["Vendor/#{framework}.framework/PrivacyInfo.xcprivacy"]]
  end
  s.frameworks = 'CoreGraphics', 'Accelerate', 'SystemConfiguration', 'AssetsLibrary',
    'CoreTelephony', 'QuartzCore', 'CoreFoundation', 'CoreLocation', 'ImageIO',
    'CoreMedia', 'CoreMotion', 'AVFoundation', 'WebKit', 'AudioToolbox', 'CFNetwork',
    'MobileCoreServices', 'AdSupport', 'ReplayKit', 'CoreNFC', 'CallKit'
  s.libraries = 'c++', 'resolv', 'z'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.user_target_xcconfig = { 'OTHER_LDFLAGS' => '$(inherited) -ObjC' }
end
