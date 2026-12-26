import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'score_photo_reader.dart';

Future<ScorePhotoScan> recognizeScorePhoto(XFile image) async => scanScorePhoto(
  await image.readAsBytes(),
  (photo, {required digitsOnly}) async {
    final channel = const MethodChannel('rally/score_photo');
    return await channel.invokeMethod<String>(
          'recognize',
          digitsOnly ? photo : image.path,
        ) ??
        '';
  },
);
