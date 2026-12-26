import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as pixels;
import 'package:rally_mobile/services/score_photo_reader.dart';

void main() {
  test('live scoreboard accepts two equal scores above 30', () {
    const scan = (text: '', board: (31, 31));
    expect(
      scorePairsFromPhoto(scan, maxScore: 99, allowTies: true, maxPairs: 5),
      [(31, 31)],
    );
    expect(
      scorePairsFromPhoto(scan, maxScore: 30, allowTies: false, maxPairs: 3),
      isEmpty,
    );
  });

  test('tournament score lines still use both score columns', () {
    const scan = (text: '21:17\n18 : 21\n21 19', board: null);
    expect(
      scorePairsFromPhoto(scan, maxScore: 30, allowTies: false, maxPairs: 3),
      [(21, 17), (18, 21), (21, 19)],
    );
  });

  test('yellow outer digits are isolated from white set counters', () async {
    final image = pixels.Image(width: 400, height: 200);
    pixels.fill(image, color: pixels.ColorRgb8(20, 20, 20));
    for (final x in [40, 300]) {
      pixels.fillRect(
        image,
        x1: x,
        y1: 40,
        x2: x + 54,
        y2: 145,
        color: pixels.ColorRgb8(245, 210, 30),
      );
    }
    pixels.fillRect(
      image,
      x1: 165,
      y1: 52,
      x2: 225,
      y2: 98,
      color: pixels.ColorRgb8(255, 255, 255),
    );
    var reads = 0;
    final scan = await scanScorePhoto(pixels.encodePng(image), (
      bytes, {
      required digitsOnly,
    }) async {
      expect(digitsOnly, isTrue);
      final crop = pixels.decodePng(bytes)!;
      expect(crop.width, lessThan(140));
      expect(crop.getPixel(0, 0).r, 255);
      expect(crop.getPixel(crop.width ~/ 2, crop.height ~/ 2).r, 0);
      return (++reads == 1) ? '31' : ' 31\n';
    });
    expect(reads, 2);
    expect(scan.board, (31, 31));
  });
}
