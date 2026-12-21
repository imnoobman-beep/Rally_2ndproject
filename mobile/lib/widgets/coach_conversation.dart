import 'package:material_ui/material_ui.dart';

import '../services/coach_chat.dart';
import '../services/gemini_coach.dart';
import 'gemini_consent.dart';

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
  bool consented = false;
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
      warning = null;
    });
    try {
      var a = chat.measured(q);
      if (a == null) {
        if (!consented) {
          if (await confirmGemini(context) != true || !mounted) return;
          consented = true;
        }
        setState(() => pending = q);
        a = await GeminiCoach.answer(chat, q);
      }
      if (!mounted) return;
      chat.turns.add((question: q, answer: a));
      if (suggestion == null) input.clear();
    } on CoachFailure catch (e) {
      warning = e.message;
    } finally {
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
                              const LinearProgressIndicator(),
                              const Text('Gemini가 답변을 만들고 있어요…'),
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
                            Text(chat.coach.summary),
                            const SizedBox(height: 10),
                            const Text(
                              '최근 두 번의 문답을 참고해요. 대화는 이 결과 화면을 닫으면 사라져요.',
                            ),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final q in [
                                  '내 기록 요약',
                                  '후반 움직임은 어땠어?',
                                  '좌우 이동은 어때?',
                                  '측정 수치 보기',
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
                        'Gemini · 온라인 코칭 · 생성한 답변은 실제 기록과 다를 수 있어요.',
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
