import 'package:flutter/foundation.dart';

import '../services/score_photo_ocr.dart'
    if (dart.library.js_interop) '../services/score_photo_ocr_web.dart';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/score_photo_reader.dart';

class ScorePhotoInput extends StatefulWidget {
  const ScorePhotoInput({
    super.key,
    required this.maxPairs,
    required this.onRead,
    this.enabled = true,
    this.maxScore = 30,
    this.allowTies = false,
    this.sideLabels = ('내 점수', '상대 점수'),
  });

  final int maxPairs;
  final ValueChanged<List<(int, int)>> onRead;
  final bool enabled;
  final int maxScore;
  final bool allowTies;
  final (String, String) sideLabels;

  @override
  State<ScorePhotoInput> createState() => _ScorePhotoInputState();
}

class _ScorePhotoInputState extends State<ScorePhotoInput> {
  bool _busy = false;

  Future<void> _read() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('카메라로 찍기'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('갤러리에서 선택'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (!mounted || source == null || !widget.enabled) return;
    setState(() => _busy = true);
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2000,
      );
      if (image == null) return;
      final scan = await recognizeScorePhoto(image);
      if (!mounted || !widget.enabled) return;
      final scores = scorePairsFromPhoto(
        scan,
        maxScore: widget.maxScore,
        allowTies: widget.allowTies,
        maxPairs: widget.maxPairs,
      );
      if (scores.isEmpty) {
        _message(
          scan.board != null
              ? '이 기록에는 ${widget.allowTies ? '' : '동점이 아닌 '}0~${widget.maxScore}점만 입력할 수 있어요.'
              : '점수를 읽기 어려워요. 양쪽 큰 숫자가 모두 보이게 찍거나 점수를 직접 입력해 주세요.',
        );
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('인식한 점수 확인'),
          content: Text(
            '${scores.map((pair) => '${pair.$1} : ${pair.$2}').join('\n')}'
            '\n\n왼쪽은 ${widget.sideLabels.$1}, 오른쪽은 ${widget.sideLabels.$2} 순서입니다.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('입력'),
            ),
          ],
        ),
      );
      if (mounted && widget.enabled && confirmed == true) widget.onRead(scores);
    } catch (_) {
      if (mounted) _message('사진에서 점수를 읽지 못했습니다. 다시 촬영하거나 직접 입력해 주세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      onPressed: _busy || !widget.enabled ? null : _read,
      icon: const Icon(Icons.document_scanner_outlined),
      label: Text(_busy ? '점수 읽는 중…' : '사진으로 점수 입력'),
    );
  }
}
