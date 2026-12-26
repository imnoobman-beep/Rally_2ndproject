import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

Future<String> recognizeScorePhoto(XFile image) async =>
    await const MethodChannel('rally/score_photo')
        .invokeMethod<String>('recognize', image.path) ??
    '';
