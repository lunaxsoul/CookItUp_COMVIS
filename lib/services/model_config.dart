/// untuk menambah model baru tanpa menyentuh kode lain.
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
  ModelConfig(
    id: 'MobileNetV4',
    asset: 'assets/models/MOBILENETV4.onnx',
    inputSize: 256,
  ),
  ModelConfig(
    id: 'EfficientNet',
    asset: 'assets/models/efficientnet.onnx',
    inputSize: 256,
  ),
  ModelConfig(
    id: 'DeiT-Tiny',
    asset: 'assets/models/DEIT_TINY.onnx',
    inputSize: 224,
  ),
  ModelConfig(
    id: 'ResNet50',
    asset: 'assets/models/RESNET50.onnx',
    inputSize: 256,
  ),
];
