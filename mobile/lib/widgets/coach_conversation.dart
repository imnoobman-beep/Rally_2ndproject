import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/coach_chat.dart';
import '../services/local_coach.dart';
import 'coach_install.dart';

class CoachConversation extends StatefulWidget {
  final CoachChat chat;
  final String scope;
  const CoachConversation({super.key, required this.chat, required this.scope});
  @override
  State<CoachConversation> createState() => _ConversationState();
}

class _ConversationState extends State<CoachConversation> {
  final input = TextEditingController();
  String? pending, warning;
  int? progress;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> send([String? suggestion]) async {
    final q = (suggestion ?? input.text).trim();
    if (q.isEmpty || pending != null || coachBusy.value) return;
    final chat = widget.chat;
    coachBusy.value = true;
    setState(() {
      pending = q;
      warning = null;
      progress = null;
    });
    try {
      var a = chat.measured(q);
      if (a == null) {
        final status = await LocalCoach.status();
        if (!mounted) return;
        if (status == 'unsupported') {
          warning = '이 기기에서는 기록 질문만 가능해요.';
          return;
        }
        final install = status == 'download';
        if (install) {
          final ok = await confirmCoachInstall(context);
          if (!mounted || ok != true) return;
          setState(() => progress = 0);
        }
        LocalCoach.channel.setMethodCallHandler((call) async {
          if (mounted && call.method == 'progress') {
            setState(() => progress = call.arguments as int);
          }
        });
        a = await chat.generate(q, install: install);
      }
      if (!mounted) return;
      chat.turns.add((question: q, answer: a));
      if (suggestion == null) input.clear();
    } on PlatformException catch (e) {
      warning = e.code == 'install'
          ? '다운로드에 실패했어요. 연결과 저장 공간을 확인해 주세요.'
          : '답변을 만들지 못했어요. 질문을 짧게 바꿔 보세요.';
    } on FormatException {
      warning = '답변을 읽기 어려워요. 질문을 다르게 표현해 주세요.';
    } on MissingPluginException {
      warning = '이 환경에서는 기록 질문만 가능해요.';
    } finally {
      LocalCoach.channel.setMethodCallHandler(null);
      coachBusy.value = false;
      if (mounted) setState(() => pending = null);
    }
  }

  Widget bubble(String text, bool mine) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .8,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: mine
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: SelectableText(
          text,
          style: TextStyle(
            color: mine ? colors.onPrimaryContainer : colors.onSurface,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final turns = chat.turns;
    final p = progress;
    final waiting = pending != null;
    return Scaffold(
      appBar: AppBar(
        title: Text('AI 코치 · P${chat.coach.report.id} · ${widget.scope}'),
        actions: [
          IconButton(
            tooltip: '대화 지우기',
            icon: const Icon(Icons.delete_outline),
            onPressed: waiting || turns.isEmpty
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('이 대화를 지울까요?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('취소'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('지우기'),
                          ),
                        ],
                      ),
                    );
                    if (mounted && ok == true) {
                      setState(() {
                        turns.clear();
                        warning = null;
                      });
                    }
                  },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: turns.length + 2,
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return Column(
                          children: [
                            if (waiting) ...[
                              bubble(pending!, true),
                              LinearProgressIndicator(
                                value: p == null || p > 100 ? null : p / 100,
                              ),
                              Text(
                                p != null && p <= 100
                                    ? '모델 다운로드 $p%'
                                    : '기기에서 답변을 만들고 있어요…',
                              ),
                            ],
                            if (warning != null) Text(warning!),
                          ],
                        );
                      }
                      if (i > turns.length) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '전체 영상 기록',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(chat.stats),
                            const SizedBox(height: 10),
                            const Text(
                              '최근 두 번의 문답을 참고해요. 대화는 이 결과 화면을 닫으면 사라져요.',
                            ),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final q in [
                                  '내 기록 요약',
                                  if (chat.coach.report.doubles)
                                    '파트너와 간격을 어떻게 맞춰?',
                                  '혼자 할 풋워크 연습을 추천해 줘',
                                ])
                                  ActionChip(
                                    label: Text(q),
                                    onPressed: waiting ? null : () => send(q),
                                  ),
                              ],
                            ),
                          ],
                        );
                      }
                      final turn = turns[turns.length - i];
                      return Column(
                        children: [
                          bubble(turn.question, true),
                          bubble(turn.answer, false),
                        ],
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Column(
                    children: [
                      Text(
                        '기기 내 AI · 생성한 답변은 실제 기록과 다를 수 있어요.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: input,
                              maxLength: 160,
                              minLines: 1,
                              maxLines: 3,
                              readOnly: waiting,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => send(),
                              decoration: const InputDecoration(
                                hintText: '경기나 연습 방법을 물어보세요',
                                counterText: '',
                              ),
                            ),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: coachBusy,
                            builder: (_, busy, child) => IconButton(
                              tooltip: '질문 보내기',
                              icon: const Icon(Icons.send),
                              onPressed: busy ? null : () => send(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
