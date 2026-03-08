import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'dart:typed_data';

class ModelCNN {
  // Variabel set
  late Interpreter _interpreter;
  XFile? filePickedImage;
  List<String> _labels = [];
  String predictedClass = '';
  bool isProcessing = false;

  Function()? onStateChange; // Callback untuk update UI

  ModelCNN({this.onStateChange});

  void _updateState() {
    if (onStateChange != null) {
      onStateChange!(); // Memanggil setState() di UI
    }
  }

  Future<void> loadModel() async {
    try {
      debugPrint('Loading model...');
      _interpreter =
          await Interpreter.fromAsset('lib/assets/model/model.tflite');
      debugPrint('Model loaded successfully');
      // Print model info
      debugPrint('Input shape: ${_interpreter.getInputTensor(0).shape}');
      debugPrint('Output shape: ${_interpreter.getOutputTensor(0).shape}');
    } catch (e) {
      debugPrint('Error loading model: $e');
    }
  }

  Future<void> loadLabels() async {
    try {
      debugPrint('Loading labels...');
      final rawLabels =
          await rootBundle.loadString('lib/assets/model/labels.txt');
      _labels = rawLabels
          .split('\n')
          .map((label) => label.trim())
          .where((label) => label.isNotEmpty)
          .toList();
      debugPrint('Labels loaded successfully: $_labels');
    } catch (e) {
      debugPrint('Error loading labels: $e');
    }
  }

  Future<void> predictByImage() async {
    try {
      isProcessing = true;
      predictedClass = 'Processing...';
      _updateState();

      final picker = ImagePicker();
      final pickedImage = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 224,
        maxHeight: 224,
      );

      if (pickedImage != null) {
        filePickedImage = pickedImage;
        _updateState();

        if (_labels.isEmpty) {
          throw Exception('Labels not loaded');
        }

        final result = await makePrediction(_interpreter, pickedImage, _labels);

        predictedClass = result;
        isProcessing = false;
        _updateState();
      } else {
        predictedClass = 'No image selected';
        isProcessing = false;
        _updateState();
      }
    } catch (e) {
      debugPrint('Error in _pickImage: $e');
      predictedClass = 'Error: $e';
      isProcessing = false;
      _updateState();
    }
  }

  Future<void> predictByCamImage() async {
    try {
      isProcessing = true;
      predictedClass = 'Processing...';
      _updateState();

      final picker = ImagePicker();
      final pickedImage = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 224,
        maxHeight: 224,
      );

      if (pickedImage != null) {
        filePickedImage = pickedImage;
        _updateState();

        // Verifikasi model dan label sudah dimuat
        if (_labels.isEmpty) {
          throw Exception('Labels not loaded');
        }

        // Lakukan prediksi
        final result = await makePrediction(_interpreter, pickedImage, _labels);

        predictedClass = result;
        isProcessing = false;
        _updateState();
      } else {
        predictedClass = 'No image selected';
        isProcessing = false;
        _updateState();
      }
    } catch (e) {
      debugPrint('Error in _pickImage: $e');
      predictedClass = 'Error: $e';
      isProcessing = false;
      _updateState();
    }
  }

  Float32List imageToByteListFloat32(
      Uint8List imageBytes, int width, int height, int channels) {
    try {
      debugPrint('Starting image processing...');

      // Decode gambar
      final image = img.decodeImage(imageBytes);
      if (image == null) {
        throw Exception('Failed to decode image');
      }

      final resizedImage = img.copyResize(image, width: width, height: height);
      var buffer = Float32List(width * height * channels);
      int pixelIndex = 0;

      // Normalisasi pixel sesuai dengan preprocessing model
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final pixel = resizedImage.getPixel(x, y);
          buffer[pixelIndex++] = pixel.r.toDouble() / 255.0;
          buffer[pixelIndex++] = pixel.g.toDouble() / 255.0;
          buffer[pixelIndex++] = pixel.b.toDouble() / 255.0;
        }
      }

      return buffer;
    } catch (e) {
      debugPrint('Error in imageToByteListFloat32: $e');
      rethrow;
    }
  }

  Future<String> makePrediction(
      Interpreter _interpreter, XFile imageFile, List<String> _labels) async {
    try {
      debugPrint('Starting prediction process...');
      debugPrint('Label count: ${_labels.length}');

      // Baca gambar
      final imageBytes = await imageFile.readAsBytes();
      debugPrint('Image file read successfully');

      // Preprocess gambar
      final input = imageToByteListFloat32(imageBytes, 224, 224, 3);
      if (input == null) {
        throw Exception('Failed to process image');
      }
      debugPrint('Image preprocessed successfully');

      // Reshape input untuk model
      final inputArray = input.reshape([1, 224, 224, 3]);
      debugPrint('Input shape after reshape: ${inputArray.shape}');

      // Siapkan output buffer
      final _outputShape = _interpreter.getOutputTensor(0).shape;
      debugPrint('Model output shape: $_outputShape');
      var output = List.filled(_outputShape[0] * _outputShape[1], 0.0)
          .reshape(_outputShape);

      // Run inference
      debugPrint('Running inference...');
      _interpreter.run(inputArray, output);
      debugPrint('Inference completed');

      // Get hasil prediksi
      List<double> predictions = output[0].cast<double>();
      debugPrint('Raw predictions: $predictions');

      List<Map<String, dynamic>> results = [];
      for (int i = 0; i < _labels.length; i++) {
        results.add({
          'label': _labels[i],
          'confidence': predictions[i] * 100,
        });
      }

      // Sort berdasarkan confidence (dari tertinggi ke terendah)
      results.sort((a, b) =>
          (b['confidence'] as double).compareTo(a['confidence'] as double));

      // Format output string dengan semua kelas dan confidence scores
      String resultText = '';
      for (var result in results) {
        resultText +=
            '${result['label']}: ${result['confidence'].toStringAsFixed(2)}%\n';
      }

      debugPrint('Full results: \n$resultText');
      return resultText;
    } catch (e, stackTrace) {
      debugPrint('Error in makePrediction: $e');
      debugPrint('Stack trace: $stackTrace');
      return 'Error: $e';
    }
  }
}
