/// add new model
class ModelConfig {
  final String id;
  final String asset;
  final String labelsAsset;
  final int inputSize;
  final List<double> mean;
  final List<double> std;
  final String inputName;

  const ModelConfig({
    required this.id,
    required this.asset,
    this.labelsAsset = 'assets/models/labels.json',
    this.inputSize = 256,
    this.mean = const [0.485, 0.456, 0.406],
    this.std = const [0.229, 0.224, 0.225],
    this.inputName = 'image',
  });
}

const List<ModelConfig> kModelConfigs = [
  ModelConfig(id: 'MobileNetV4', asset: 'assets/models/MobileNetV4.onnx'),
  ModelConfig(id: 'EfficientNet', asset: 'assets/models/EfficientNet.onnx'),
  ModelConfig(id: 'ResNet50', asset: 'assets/models/ResNet50.onnx'),
  ModelConfig(id: 'EfficientViT', asset: 'assets/models/EfficientVIT.onnx'),
  ModelConfig(id: 'TinyViT-5M', asset: 'assets/models/TinyVit5m.onnx'),
];