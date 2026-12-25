import 'gemini_consent.dart';
import 'coach_conversation.dart';
import '../services/coach_chat.dart';

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';

import '../services/gemini_coach.dart';
import '../services/movement_coach.dart';
import '../theme.dart';

class CoachPanel extends StatefulWidget {
  final MovementCoach coach;
  final String scope;
  final Object? session;
  final VoidCallback? onChat;
  const CoachPanel({
    super.key,
    required this.coach,
    this.scope = '전체 영상',
    this.session,
    this.onChat,
  });
  @override
  State<CoachPanel> createState() => _CoachPanelState();
}

class _CoachPanelState extends State<CoachPanel> {
  static final answers = Expando<String>();
  static final busy = coachBusy;
  static final chats = Expando<Map<int, CoachChat>>();
  String? message;

  bool running = false;

  Future<void> run() async {
    if (busy.value) return;
    busy.value = true;
    final coach = widget.coach;
    setState(() {
      running = false;
      message = null;
    });
    try {
      if (await confirmGemini(context) != true || !mounted) return;
      setState(() => running = true);
      final answer = await GeminiCoach.answer(
        CoachChat(coach),
        '내 기록을 바탕으로 다음에 연습할 동작 하나를 추천해 주세요.',
      );
      answers[coach] = answer;
    } on CoachFailure catch (e) {
      message = e.message;
    } finally {
      busy.value = false;
      if (mounted) {
        setState(() {
          running = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    final answer = answers[widget.coach];

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: busy,
            builder: (_, waiting, child) => FilledButton.icon(
              icon: const Icon(Icons.chat_outlined),
              label: const Text('AI 코치와 대화하기'),
              onPressed: waiting
                  ? null
                  : () {
                      final threads = chats[widget.session ?? widget.coach] ??=
                          <int, CoachChat>{};
                      final chat = threads.putIfAbsent(
                        widget.coach.report.id,
                        () => CoachChat(widget.coach),
                      );
                      widget.onChat?.call();
                      Navigator.push(
                        context,
                        rallyNightRoute<void>(
                          (_) => CoachConversation(
                            chat: chat,
                            scope: widget.scope,
                          ),
                        ),
                      );
                    },
            ),
          ),
          if (!widget.coach.report.eligible)
            const Text('일반 연습에 대해 질문할 수 있어요.')
          else if (answer != null) ...[
            Text(
              'AI 코치 · P${widget.coach.report.id}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(answer),
          ] else if (running) ...[
            const LinearProgressIndicator(),
            const Text('Gemini가 연습 방법을 만들고 있어요…'),
          ] else
            ValueListenableBuilder<bool>(
              valueListenable: busy,
              builder: (_, waiting, child) => OutlinedButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: Text(waiting ? '다른 코칭 생성 중' : 'AI 코치에게 연습 방법 받기'),
                onPressed: waiting ? null : run,
              ),
            ),
          if (message != null) Text(message!),
          Text(
            'Gemini · 온라인 코칭 · AI 제안은 부정확할 수 있어요.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
