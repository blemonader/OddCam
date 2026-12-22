import 'dart:io';
import 'package:flutter/services.dart';

/// Keep the private copy if the system library is unavailable.
Future<String> publishCapture(String path) async {
  if (!Platform.isAndroid) return path;
  const channel = MethodChannel('oddcam/gallery');
  try {
    final location = await channel.invokeMethod<String>('publish', path);
    if (location == null) return path;
    try {
      await File(path).delete();
    } on FileSystemException {
      /* Already published. */
    }
    return location;
  } on PlatformException {
    return path;
  }
}
