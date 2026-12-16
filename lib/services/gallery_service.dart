import 'package:flutter/services.dart';

/// Saves a PNG report to the phone gallery (Pictures/Printora).
class GalleryService {
  static const MethodChannel _channel = MethodChannel('printora/gallery');

  /// Returns where the image was saved, or throws if saving is not possible.
  static Future<String> saveImage(Uint8List png, String name) async {
    final path = await _channel.invokeMethod<String>('saveImage', {'bytes': png, 'name': name});
    return path ?? '';
  }
}
