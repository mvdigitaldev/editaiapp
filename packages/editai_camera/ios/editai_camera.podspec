Pod::Spec.new do |s|
  s.name             = 'editai_camera'
  s.version          = '0.1.0'
  s.summary          = 'Câmera nativa do Editaí'
  s.description      = 'AVFoundation + Core Image: qualidade máxima, 48 MP, nitidez e análise de luz.'
  s.homepage         = 'https://editai.app'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Editai' => 'dev@editai.app' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.frameworks       = 'AVFoundation', 'CoreImage', 'CoreMedia', 'CoreVideo'
  # Piscada confiável (blendshapes eyeBlink). Mesma versão do beauty_mediapipe.
  s.dependency 'MediaPipeTasksVision', '0.10.21'
  s.static_framework = true
end
