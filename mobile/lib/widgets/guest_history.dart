import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../services/guest_records.dart';
import '../services/court_tracking.dart';
import 'track_results.dart';
import 'growth_panel.dart';

class SaveGuestRecord extends StatefulWidget {
  final CourtTracker tracker;
  final int duration;
  const SaveGuestRecord({
    super.key,
    required this.tracker,
    required this.duration,
  });
  @override
  State<SaveGuestRecord> createState() => _SaveGuestRecordState();
}

class _SaveGuestRecordState extends State<SaveGuestRecord> {
  bool saving = false, saved = false;
  Future<void> save() async {
    var name = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이 기기에 기록 저장'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('원본 영상은 저장하지 않아요. 이 기기의 다른 사용자(회원·게스트)도 기록을 볼 수 있어요.'),
            TextField(
              decoration: const InputDecoration(labelText: '영상 이름 (선택)'),
              maxLength: 24,
              onChanged: (v) => name = v.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    if (utf8.encode(name).length > 144) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상 이름을 더 짧게 입력해 주세요.')));
      return;
    }
    setState(() => saving = true);
    try {
      final box = await GuestRecords.shared.open();
      await GuestRecords.save(box, widget.tracker, widget.duration, name);
      saved = true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장하지 못했어요. 기기 저장 공간을 확인해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: Icon(saved ? Icons.check : Icons.save_outlined),
    onPressed: saving || saved ? null : save,
    label: Text(
      saved
          ? '기기에 저장됨'
          : saving
          ? '저장 중…'
          : '분석 기록 저장',
    ),
  );
}

class GuestHistory extends StatefulWidget {
  final LazyBox<String>? box;
  final bool mineOnly;
  const GuestHistory({super.key, this.box, this.mineOnly = false});
  @override
  State<GuestHistory> createState() => _GuestHistoryState();
}

class _GuestHistoryState extends State<GuestHistory> {
  late Future<LazyBox<String>> store = widget.box == null
      ? GuestRecords.shared.open()
      : Future.value(widget.box!);
  int limit = 10;
  late final account = GuestRecords.owner;
  late final Stream<Map<String, int>> personal = store.asStream().asyncExpand(
    (box) => Stream<void>.multi((events) {
      final sub = box.watch().listen(
        (_) => events.add(null),
        onError: events.addError,
        onDone: events.close,
      );
      events.onCancel = sub.cancel;
      events.add(null);
    }).asyncMap((_) => GuestRecords.mine(box, account)),
  );

  Widget myList(LazyBox<String> box) => StreamBuilder<Map<String, int>>(
    stream: personal,
    builder: (context, s) {
      if (s.hasError) return const Text('기기 기록을 불러오지 못했어요.');
      final rows = s.data;
      if (rows == null) return const LinearProgressIndicator();
      if (rows.isEmpty) {
        return const Text('영상 분석에서 본인을 지정한 영상이 여기에 쌓여요. 단식은 자동으로 추가돼요.');
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GrowthPanel(key: ObjectKey(rows), box: box, rows: rows),
          Text('이 기기에 저장한 영상 ${rows.length}개'),
          for (final e in rows.entries.take(limit))
            tile(box, e.key, player: e.value),
          if (rows.length > limit)
            TextButton(
              onPressed: () => setState(() => limit += 10),
              child: const Text('더 보기'),
            ),
        ],
      );
    },
  );

  Future<void> openRecord(LazyBox<String> box, String key, String title) async {
    try {
      final tracker = await GuestRecords.read(box, key);
      final video = await GuestRecords.videoPath(box, key);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: TrackResults(
                      videoPath: video,
                      tracker: tracker,
                      durationMs: jsonDecode(key)[2] as int,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('기록을 열 수 없어요.')));
      }
    }
  }

  Future<void> remove(LazyBox<String> box, String key, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('분석 기록 삭제'),
        content: Text('‘$title’ 기록과 앱에 저장된 영상 사본을 삭제할까요? 갤러리 원본은 유지돼요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await GuestRecords.remove(box, key);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('삭제하지 못했어요.')));
      }
    }
  }

  Widget tile(LazyBox<String> box, String key, {int? player}) {
    var title = '읽을 수 없는 기록', info = '';
    try {
      final meta = jsonDecode(key) as List;
      final time = DateTime.fromMicrosecondsSinceEpoch(meta[0])
          .toString()
          .substring(0, 16);
      final mode = meta[1] == 1 ? '단식' : '복식';
      final scope = meta.length > 4 && meta[4] == 'near' ? ' · 가까운 쪽' : '';
      final name = utf8.decode(base64Url.decode(meta[3]));
      title = name.isEmpty ? '$mode 영상' : name;
      info = '$time · $mode$scope · ${(meta[2] / 1000).ceil()}초';
    } catch (_) {
      /* Allow removal of a damaged entry. */
    }
    return Card(
      child: ListTile(
        title: Text(title),
        subtitle: Text(info),
        onTap: () => openRecord(box, key, title),
        trailing: player != null
            ? Text('P$player · 나')
            : IconButton(
                tooltip: '기록 삭제',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => remove(box, key, title),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LazyBox<String>>(
    future: store,
    builder: (context, s) {
      if (s.hasError) {
        return TextButton(
          onPressed: () => setState(() => store = GuestRecords.shared.open()),
          child: const Text('기록을 불러오지 못했어요. 다시 시도'),
        );
      }
      if (!s.hasData) return const Text('기록을 불러오는 중…');
      final box = s.data!;
      if (widget.mineOnly) {
        return myList(box);
      }
      return StreamBuilder<BoxEvent>(
        stream: box.watch(),
        builder: (context, _) {
          final keys = box.keys.cast<String>().toList()
            ..sort((a, b) => b.compareTo(a));
          if (keys.isEmpty) {
            return const Text('아직 기록이 없어요. 전체 영상을 분석하면 여기에 표시돼요.');
          }
          return Column(
            children: [
              const Text('이 기기의 회원과 게스트가 함께 보는 기록이에요.'),
              for (final k in keys.take(limit)) tile(box, k),
              if (keys.length > limit)
                TextButton(
                  onPressed: () => setState(() => limit += 10),
                  child: const Text('더 보기'),
                ),
            ],
          );
        },
      );
    },
  );
}
