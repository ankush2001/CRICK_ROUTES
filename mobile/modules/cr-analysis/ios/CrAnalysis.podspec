Pod::Spec.new do |s|
  s.name = 'CrAnalysis'
  s.version = '1.0.0'
  s.summary = 'Local Crick Routes video analysis'
  s.description = 'Expo bridge for the existing on-device analysis engine.'
  s.author = 'Crick Routes'
  s.homepage = 'https://github.com/ankush2001/CRICK_ROUTES'
  s.license = { :type => 'Proprietary' }
  s.platform = :ios, '18.0'
  s.source = { :git => 'https://github.com/ankush2001/CRICK_ROUTES.git' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  %w[CRContract CRDomain CREngines CRPoseVision CRBallVision].each { |name| s.dependency name }
  s.source_files = '**/*.swift'
  s.frameworks = 'Compression'
  s.swift_version = '6.0'
end
