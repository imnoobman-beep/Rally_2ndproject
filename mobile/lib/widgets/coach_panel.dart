import 'coach_install.dart';
import 'coach_conversation.dart';
import '../services/coach_chat.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/local_coach.dart';
import '../services/movement_coach.dart';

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
  int? percent;
  bool running = false;

  Future<void> run() async {
    if (busy.value) return;
    busy.value = true;
    final coach = widget.coach;
    setState(() {
      running = true;
      message = null;
    });
    try {
      final status = await LocalCoach.status();
      if (!mounted) return;
      if (status == 'unsupported') {
        message = '이 기기에서는 위의 기본 코칭을 이용해 주세요. 생성 기능은 ARM64 안드로이드 전용이에요.';
        return;
      }
      final install = status == 'download';
      if (install) {
        final ok = await confirmCoachInstall(context);
        if (!mounted || ok != true) return;
        setState(() => percent = 0);
      }
      LocalCoach.channel.setMethodCallHandler((call) async {
        if (mounted && call.method == 'progress') {
          setState(() => percent = call.arguments as int);
        }
      });
      final answer = await LocalCoach.generate(coach, install: install);
      if (LocalCoach.accept(answer)) {
        answers[coach] = answer;
      } else {
        message = '생성한 문장을 확인하기 어려워 위의 기본 제안을 유지했어요.';
      }
    } on PlatformException catch (e) {
      message = e.code == 'install'
          ? '모델을 받지 못했어요. 네트워크와 여유 공간을 확인해 주세요.'
          : '코칭을 생성하지 못했어요. 위의 기본 제안을 참고해 주세요.';
    } on MissingPluginException {
      message = '이 기기에서는 기본 코칭을 이용해 주세요.';
    } finally {
      LocalCoach.channel.setMethodCallHandler(null);
      busy.value = false;
      if (mounted) {
        setState(() {
          running = false;
          percent = null;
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
    final p = percent;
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
                        MaterialPageRoute(
                          builder: (_) => CoachConversation(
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
            LinearProgressIndicator(
              value: p != null && p < 101 ? p / 100 : null,
            ),
            Text(p != null && p < 101 ? '모델 다운로드 $p%' : '기기에서 연습 방법을 만들고 있어요…'),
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
            'Qwen3 0.6B · 기기 내 생성 · AI 제안은 부정확할 수 있어요.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
