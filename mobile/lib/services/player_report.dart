import 'dart:ui';

import 'court_tracking.dart';

class PlayerReport {
  static const zones = ['전위', '중위', '후위'];
  static const cols = 6, rows = 9;
  final int id, total;
  final bool far, doubles;
  final bins = List<int>.filled(cols * rows, 0);
  final counts = [0, 0, 0];
  int observed = 0, usable = 0, segments = 0;
  bool jump = false;
  double meters = 0;

  PlayerReport(CourtTracker tracker, this.id)
    : total = tracker.frames.length,
      far = !tracker.nearOnly && id <= tracker.perSide,
      doubles = tracker.perSide == 2 {
    Offset? last;
    int run = 0;
    void finish() {
      if (run * stepMs >= 1000) usable += run;
      run = 0;
    }

    for (final (index, frame) in tracker.frames.indexed) {
      if (tracker.breaks.contains(index)) {
        finish();
        last = null;
      }
      final p = frame[id];
      final depth = p == null ? -1.0 : (far ? 6.7 - p.dy : p.dy - 6.7);
      if (p == null ||
          !p.isFinite ||
          p.dx < 0 ||
          p.dx > 6.1 ||
          depth < 0 ||
          depth > 6.7) {
        finish();
        last = null;
        continue;
      }
      if (last != null) {
        final d = (p - last).distance;
        if (d > 10 * stepMs / 1000) {
          jump = true;
          finish();
        } else {
          segments++;
          meters += d;
        }
      }
      last = p;
      run++;
      observed++;
      final x = (p.dx / 6.1 * cols).floor().clamp(0, cols - 1);
      final y = (depth / 6.7 * rows).floor().clamp(0, rows - 1);
      bins[y * cols + x]++;
      counts[y ~/ 3]++;
    }
    finish();
  }

  double share(int zone) => observed == 0 ? 0 : counts[zone] / observed;
  bool get eligible =>
      !jump && usable * stepMs >= 5000 && usable >= total * 0.8;
  String get advice {
    if (jump) return '위치가 갑자기 바뀐 구간이 있어 코칭을 보류했어요. 코트 기준점과 선수 번호를 확인해 주세요.';
    if (!eligible) {
      return '연속 감지 구간이 부족해요. 1초 이상 이어지는 구간이 총 5초 이상이고 영상의 80% 이상이어야 코칭을 제공해요.';
    }
    final focus = share(0) >= 0.5
        ? 0
        : share(2) >= 0.5
        ? 2
        : 1;
    final cue = doubles
        ? [
            '파트너가 뒤에서 공격할 때 네트 앞을 지키고, 우리 팀이 높게 올리면 파트너와 좌우 수비 전환을 연습해 보세요.',
            '파트너와 나란히 수비하다가 공격 기회가 생기면 한 명이 앞으로 들어가는 전환을 연습해 보세요.',
            '뒤에서 공격한 뒤 파트너의 위치를 확인하고, 수비로 바뀔 때 빈 쪽으로 이동하는 연습을 해보세요.',
          ][focus]
        : [
            '네트 앞으로 들어간 뒤 첫 발을 뒤로 밀어 중앙으로 돌아오는 연습을 해보세요.',
            '중앙에서 앞뒤로 두 발씩 이동하고 다시 준비 자세를 잡는 연습을 해보세요.',
            '후위에서 친 뒤 중앙으로 복귀해 짧은 공에 대비하는 연습을 해보세요.',
          ][focus];
    final summary = focus == 1 && share(1) < 0.5
        ? '한 구역에 절반 이상 머물지 않았어요.'
        : '감지된 위치의 ${(share(focus) * 100).round()}%가 ${zones[focus]}였어요.';
    return '$summary $cue';
  }
}
