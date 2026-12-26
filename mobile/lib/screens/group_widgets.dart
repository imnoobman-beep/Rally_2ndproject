import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../widgets/login_prompt.dart';

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// 12월 25일 (금). 올해가 아니면 연도를 붙입니다.
String groupDay(DateTime value) =>
    '${value.year == DateTime.now().year ? '' : '${value.year}년 '}'
    '${value.month}월 ${value.day}일 (${_weekdays[value.weekday - 1]})';

/// 오후 7:05
String groupTime(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  return '${value.hour < 12 ? '오전' : '오후'} $hour:${value.minute.toString().padLeft(2, '0')}';
}

String groupDate(BuildContext context, DateTime value) =>
    '${groupDay(value)} ${groupTime(value)}';

String groupFee(int amount) => amount == 0 ? '무료' : groupWon(amount);

String groupWon(int amount) =>
    "${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}원";

Future<DateTime?> selectGroupDate(
  BuildContext context,
  DateTime? current,
) async {
  final now = DateTime.now();
  final today = DateUtils.dateOnly(now);
  final lastDate = DateTime(now.year + 5, 12, 31);
  final defaultDate =
      current == null || current.isBefore(today) || current.isAfter(lastDate)
      ? now
      : current;
  final date = await showDatePicker(
    context: context,
    initialDate: defaultDate,
    firstDate: today,
    lastDate: lastDate,
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(defaultDate),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

Future<bool> confirmGroupAction(
  BuildContext context,
  String title,
  String action, {
  String? detail,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: detail == null ? null : Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('돌아가기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// 신청할 때 함께 남기는 짧은 소개입니다.
class ApplicationMessageField extends StatelessWidget {
  const ApplicationMessageField({
    super.key,
    required this.controller,
    required this.enabled,
  });
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    maxLength: 200,
    minLines: 1,
    maxLines: 3,
    decoration: const InputDecoration(
      labelText: '신청 메시지 (선택)',
      hintText: '실력이나 경력, 인사말을 남겨 보세요.',
    ),
  );
}

class GroupLoad<T> extends StatelessWidget {
  const GroupLoad({
    super.key,
    required this.future,
    required this.retry,
    required this.builder,
    this.unavailableHeader,
  });
  final Future<T> future;
  final VoidCallback retry;
  final Widget Function(T value) builder;
  final Widget? unavailableHeader;

  Widget _unavailable(Widget content) => unavailableHeader == null
      ? content
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [unavailableHeader!, content],
        );

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return _unavailable(
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        if (error is GroupRequestException && error.statusCode == 401) {
          return _unavailable(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              child: LoginPrompt(error.message),
            ),
          );
        }
        return _unavailable(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  error is GroupRequestException
                      ? error.message
                      : '정보를 불러오지 못했습니다.',
                ),
                TextButton(onPressed: retry, child: const Text('다시 시도')),
              ],
            ),
          ),
        );
      }
      return builder(snapshot.requireData);
    },
  );
}

class GroupEmpty extends StatelessWidget {
  const GroupEmpty(
    this.message, {
    super.key,
    this.icon = Icons.event_busy_outlined,
  });
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// 이름처럼 짧은 정보를 나란히 보여 주는 표시. 누를 수 없습니다.
class GroupTag extends StatelessWidget {
  const GroupTag(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(text),
    ),
  );
}
