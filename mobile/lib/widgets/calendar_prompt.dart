import 'package:material_ui/material_ui.dart';

Future<bool?> askToAddToCalendar(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('달력에도 추가할까요?'),
    content: const Text('홈 달력에 경기 날짜와 장소를 저장합니다.'),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('아니오'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('예'),
      ),
    ],
  ),
);
