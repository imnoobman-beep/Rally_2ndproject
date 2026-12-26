import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as pixels;

typedef ScorePhotoScan = ({String text, (int, int)? board});
typedef PhotoRecognizer = Future<String> Function(
  Uint8List bytes, {
  required bool digitsOnly,
});

Future<ScorePhotoScan> scanScorePhoto(
  Uint8List photo,
  PhotoRecognizer recognize,
) async {
  final digits = scoreboardDigits(photo);
  if (digits != null) {
    Future<int?> read(Uint8List bytes) async {
      final text = await recognize(bytes, digitsOnly: true);
      return int.tryParse(text.replaceAll(RegExp(r'\s+'), '').trim());
    }

    final left = await read(digits.$1);
    final right = await read(digits.$2);
    if (left != null && right != null) return (text: '', board: (left, right));
    // The picture was a scoreboard. Do not substitute the small set counters.
    return (text: '', board: null);
  }
  return (text: await recognize(photo, digitsOnly: false), board: null);
}

List<(int, int)> scorePairsFromPhoto(
  ScorePhotoScan scan, {
  required int maxScore,
  required bool allowTies,
  required int maxPairs,
}) {
  bool valid((int, int) pair) =>
      pair.$1 >= 0 &&
      pair.$2 >= 0 &&
      pair.$1 <= maxScore &&
      pair.$2 <= maxScore &&
      (allowTies || pair.$1 != pair.$2);

  if (scan.board case final pair?) return valid(pair) ? [pair] : [];
  final patterns = RegExp(
    r'(?<![\d:\-])([0-9]{1,2})[ \t]*[:：–−\-][ \t]*([0-9]{1,2})(?![\d:\-])|^[ \t]*([0-9]{1,2})[ \t]+([0-9]{1,2})[ \t]*$',
    multiLine: true,
  );
  final pairs = [
    for (final match in patterns.allMatches(scan.text))
      (int.parse(match[1] ?? match[3]!), int.parse(match[2] ?? match[4]!)),
  ];
  if (pairs.isEmpty) {
    final separate = RegExp(r'^\s*(\d{1,2})\s*\n\s*(\d{1,2})\s*$')
        .firstMatch(scan.text);
    if (separate != null) {
      pairs.add((int.parse(separate[1]!), int.parse(separate[2]!)));
    }
  }
  if (pairs.length > 1 && pairs.any((pair) => pair.$1 == pair.$2)) return [];
  return pairs.length <= maxPairs && pairs.every(valid) ? pairs : [];
}

/// Extracts high-contrast yellow scoreboard digits. The white set counters
/// do not enter the mask. Both sides must contain similarly sized tall marks.
(Uint8List, Uint8List)? scoreboardDigits(Uint8List bytes) {
  pixels.Image? decoded;
  try {
    decoded = pixels.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (decoded == null) return null;
  final oriented = pixels.bakeOrientation(decoded);
  final image = oriented.width > 1000
      ? pixels.copyResize(oriented, width: 1000)
      : oriented;
  final halves = [_YellowArea(image), _YellowArea(image)];
  for (final pixel in image) {
    if (_isYellow(pixel)) {
      halves[pixel.x < image.width ~/ 2 ? 0 : 1].include(pixel.x, pixel.y);
    }
  }
  final [left, right] = halves;
  if (!left.isScoreSized || !right.isScoreSized) return null;
  final overlap =
      math.min(left.bottom, right.bottom) - math.max(left.top, right.top);
  final tallest = math.max(left.height, right.height);
  final gap = right.left - left.right;
  if (overlap < tallest * .6 ||
      gap < image.width * .08 ||
      math.min(left.height, right.height) < tallest * .65) {
    return null;
  }
  return (left.mask(), right.mask());
}

bool _isYellow(pixels.Pixel pixel) =>
    pixel.r >= 144 &&
    pixel.g >= 122 &&
    pixel.b <= math.min(pixel.r, pixel.g) * .62 &&
    (pixel.r - pixel.g).abs() <= math.max(pixel.r, pixel.g) * .38;

class _YellowArea {
  _YellowArea(this.image) : left = image.width, top = image.height;

  final pixels.Image image;
  int left, top;
  int right = -1, bottom = -1, count = 0;

  int get height => bottom - top + 1;
  int get width => right - left + 1;
  bool get isScoreSized =>
      height >= image.height * .17 &&
      width >= image.width * .045 &&
      count >= width * height * .18;

  void include(int x, int y) {
    left = math.min(left, x);
    right = math.max(right, x);
    top = math.min(top, y);
    bottom = math.max(bottom, y);
    count++;
  }

  Uint8List mask() {
    const margin = 18;
    final result = pixels.Image(
      width: width + 2 * margin,
      height: height + 2 * margin,
    );
    pixels.fill(result, color: pixels.ColorRgb8(255, 255, 255));
    for (var y = top; y <= bottom; y++) {
      for (var x = left; x <= right; x++) {
        if (_isYellow(image.getPixel(x, y))) {
          result.setPixelRgb(x - left + margin, y - top + margin, 0, 0, 0);
        }
      }
    }
    // A flip scoreboard uses unusually tall digits. Bring their proportions
    // closer to printed numerals and preserve the white margin for OCR.
    final scale = (160 / result.height).clamp(.5, 2.0);
    final normalized = pixels.copyResize(
      result,
      width: (result.width * scale).round(),
      height: (result.height * scale * .65).round(),
      interpolation: pixels.Interpolation.average,
    );
    return pixels.encodePng(normalized);
  }
}
