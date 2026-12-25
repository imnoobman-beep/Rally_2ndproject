import 'package:flutter/foundation.dart';

import '../services/score_photo_ocr.dart'
    if (dart.library.js_interop) '../services/score_photo_ocr_web.dart';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

class ScorePhotoInput extends StatefulWidget {
  const ScorePhotoInput({
    super.key,
    required this.maxPairs,
    required this.onRead,
    this.enabled = true,
    this.sideLabels = ('내 점수', '상대 점수'),
  });

  final int maxPairs;
  final ValueChanged<List<(int, int)>> onRead;
  final bool enabled;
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
      final text = await recognizeScorePhoto(image);
      if (!mounted || !widget.enabled) return;
      final scores =
          [
                for (final match in RegExp(
                  r'(?<![\d:\-])([0-9]{1,2})[ \t]*[:：–−\-][ \t]*([0-9]{1,2})(?![\d:\-])|^[ \t]*([0-9]{1,2})[ \t]+([0-9]{1,2})[ \t]*$',
                  multiLine: true,
                ).allMatches(text))
                  (
                    int.parse(match[1] ?? match[3]!),
                    int.parse(match[2] ?? match[4]!),
                  ),
              ]
              .where(
                (pair) => pair.$1 <= 30 && pair.$2 <= 30 && pair.$1 != pair.$2,
              )
              .toList();
      if (scores.isEmpty || scores.length > widget.maxPairs) {
        _message('점수를 구분하기 어렵습니다. 21:17처럼 표시된 점수만 찍어 주세요.');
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
