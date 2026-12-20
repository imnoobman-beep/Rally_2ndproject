import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'court_tracking.dart';
import 'guest_records.dart';

class BackgroundAnalysis extends ChangeNotifier {
  static final shared = BackgroundAnalysis();
  static const channel = MethodChannel('rally/background');
  bool saved = false;
  bool running = false, cancelled = false, saving = false;
  double progress = 0;
  String? message;
  bool notifications = true;

  void cancel() {
    if (!running || saving) return;
    cancelled = true;
    notifyListeners();
  }

  Future<CourtTracker?> run(
    String path,
    int duration,
    CourtMap map,
    int players,
  ) async {
    if (running) throw StateError('Analysis in progress');
    running = true;
    saved = false;
    saving = false;
    cancelled = false;
    progress = 0;
    message = null;
    notifications = true;
    notifyListeners();
    var started = false;
    int last = -1;
    try {
      notifications = await channel.invokeMethod<bool>('permission') ?? false;
      if (cancelled) return null;
      await channel.invokeMethod('start');
      started = true;
      final t = await trackVideo(
        path,
        duration,
        map,
        players,
        () => cancelled,
        (p) {
          progress = p;
          final percent = (p * 100).floor();
          if (percent != last) {
            last = percent;
            unawaited(
              channel
                  .invokeMethod<void>('progress', percent)
                  .catchError((Object _) {}),
            );
            notifyListeners();
          }
        },
      );
      if (cancelled) return null;
      if (!t.frames.any((row) => row.isNotEmpty)) {
        message = '가까운 쪽 선수를 찾지 못했어요. 코트 기준점을 확인해 주세요.';
        return null;
      }
      saving = true;
      notifyListeners();
      try {
        final box = await GuestRecords.shared.open();
        final copied = await GuestRecords.saveWithVideo(box, t, duration, path);
        saved = true;
        message = copied
            ? '분석 완료 · 이 기기에 영상과 기록을 저장했어요.'
            : '기록만 저장됐어요. 영상 복사에 실패해 원본을 다시 연결해야 해요.';
      } on Exception {
        message = '자동 저장에 실패했어요. 결과 화면에서 다시 저장해 주세요.';
      }
      return t;
    } on Exception {
      message = '백그라운드 분석에 실패했어요. 다시 시도해 주세요.';
      return null;
    } finally {
      if (cancelled) message = '분석을 중단했어요.';
      if (started) {
        try {
          await channel.invokeMethod('finish', cancelled ? null : message);
        } on PlatformException {
          /* Activity closing. */
        }
      }
      running = false;
      saving = false;
      notifyListeners();
    }
  }
}
