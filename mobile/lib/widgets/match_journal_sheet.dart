import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';

const _forest = RallyDesign.green;
const _sand = RallyDesign.surface;

/// [selfReview]가 true면 본인만 보는 자기 리뷰, 아니면 참여자끼리 보는 활동 기록을 엽니다.
/// 저장했으면 true를 돌려줍니다.
Future<bool> showMatchJournal(
  BuildContext context,
  dynamic match, {
  required bool selfReview,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: RallyDesign.background,
      builder: (_) => MatchJournalSheet(match: match, selfReview: selfReview),
    ) ??
    false;

class MatchJournalSheet extends StatefulWidget {
  const MatchJournalSheet({
    super.key,
    required this.match,
    required this.selfReview,
  });

  final dynamic match;
  final bool selfReview;

  @override
  State<MatchJournalSheet> createState() => _MatchJournalSheetState();
}

class _MatchJournalSheetState extends State<MatchJournalSheet> {
  final _content = TextEditingController();
  int _rating = 3;
  bool _saving = false;
  bool _written = false;
  bool _failed = false;
  List<dynamic>? _others;
  String? _message;

  int get _id => (widget.match['id'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    final rows = widget.selfReview
        ? await MatchApi.fetchSelfReviews()
        : await MatchApi.fetchActivities(_id);
    if (!mounted) return;
    setState(() {
      // 읽지 못했을 때 빈 칸을 보여 주면 이미 쓴 글을 덮어쓸 수 있습니다.
      _failed = rows == null;
      if (rows == null) return;
      final mine = rows
          .where((row) => row['mine'] == true && row['matchId'] == _id)
          .firstOrNull;
      _others = rows.where((row) => row['mine'] != true).toList();
      if (mine != null) {
        _written = true;
        _content.text = (mine['content'] ?? '').toString();
        _rating = (mine['rating'] as num?)?.toInt() ?? _rating;
      }
    });
  }

  Future<void> _save() async {
    final text = _content.text.trim();
    if (text.isEmpty) {
      setState(() => _message = '내용을 입력해 주세요.');
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    final error = widget.selfReview
        ? await MatchApi.saveSelfReview(_id, _rating, text)
        : await MatchApi.saveActivity(_id, text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _message = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final self = widget.selfReview;
    final others = _others;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              self ? '경기 후 자기 리뷰' : '경기 활동 기록',
              style: const TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.subtitleSize,
                fontWeight: AppText.subtitleWeight,
                color: _forest,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.match['title'] ?? ''} · ${widget.match['matchDate'] ?? ''}\n'
              '${self ? '나만 볼 수 있어요. 마이페이지에 모여요.' : '이 경기 참여자끼리 함께 봐요.'}',
              style: const TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.detailSize,
                fontWeight: AppText.detailWeight,
                color: RallyDesign.muted,
              ),
            ),
            const SizedBox(height: 12),
            if (_failed) ...[
              const Text('기록을 불러오지 못했어요. 로그인과 인터넷 연결을 확인해 주세요.'),
              TextButton(onPressed: _load, child: const Text('다시 시도')),
            ] else if (others == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              for (final row in others)
                if (!self)
                  Card(
                    color: _sand,
                    elevation: 0,
                    child: ListTile(
                      title: Text((row['content'] ?? '').toString()),
                      subtitle: Text(
                        '${row['authorName'] ?? ''} · ${row['updatedAt'] ?? ''}',
                      ),
                    ),
                  ),
              if (self) ...[
                const Text('오늘 내 경기는 몇 점?', textAlign: TextAlign.center),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var star = 1; star <= 5; star++)
                      IconButton(
                        tooltip: '$star점',
                        onPressed: _saving
                            ? null
                            : () => setState(() => _rating = star),
                        icon: Icon(
                          star <= _rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: Colors.amber,
                          size: 34,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              TextField(
                controller: _content,
                enabled: !_saving,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: self ? '내 자기 리뷰' : '내 활동 기록',
                  hintText: self
                      ? '잘한 점, 아쉬운 점, 다음에 해 볼 것을 적어 보세요.'
                      : '경기 흐름이나 기억에 남는 순간을 적어 보세요.',
                  filled: true,
                  fillColor: Colors.white,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_message case final message?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _forest,
                  minimumSize: const Size(0, 50),
                ),
                onPressed: _saving ? null : _save,
                child: Text(
                  _saving
                      ? '저장 중…'
                      : _written
                      ? '수정한 내용 저장'
                      : '저장하기',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
