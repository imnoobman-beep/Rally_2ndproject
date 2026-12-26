import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';
import '../services/match_score.dart';
import '../widgets/login_prompt.dart';
import '../widgets/match_journal_sheet.dart';

/// 마이페이지: 내가 참여해 끝난 경기마다 자기 리뷰를 쓰고 다시 봅니다.
class MatchSelfReviewScreen extends StatefulWidget {
  const MatchSelfReviewScreen({super.key, required this.memberId});
  final String memberId;

  @override
  State<MatchSelfReviewScreen> createState() => _MatchSelfReviewScreenState();
}

class _MatchSelfReviewScreenState extends State<MatchSelfReviewScreen> {
  static const forest = RallyDesign.green;
  List<dynamic>? _matches;
  Map<dynamic, dynamic> _reviews = const {};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.memberId.isNotEmpty) _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    final results = await Future.wait([
      MatchApi.fetchMatches(memberId: widget.memberId),
      MatchApi.fetchSelfReviews(),
    ]);
    if (!mounted) return;
    final [matches, reviews] = results;
    setState(() {
      _failed = matches == null || reviews == null;
      if (matches == null || reviews == null) return;
      _reviews = {for (final review in reviews) review['matchId']: review};
      _matches = matches
          .where(
            (match) =>
                match['status'] == 'COMPLETED' &&
                isMatchParticipant(match, widget.memberId),
          )
          .toList();
    });
  }

  Widget _tile(dynamic match) {
    final review = _reviews[match['id']];
    final stars = (review?['rating'] as num?)?.toInt() ?? 0;
    final score = MatchScore.fromMatch(match);
    return Card(
      color: RallyDesign.surface,
      elevation: 0,
      child: ListTile(
        title: Text(
          '${match['title'] ?? ''}  (${score.summary})',
          style: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.itemSize,
            fontWeight: AppText.itemWeight,
          ),
        ),
        subtitle: Text(
          [
            '${match['matchDate'] ?? ''} · ${match['matchType'] ?? ''}',
            if (review != null)
              '${'★' * stars}${'☆' * (5 - stars)}\n${review['content'] ?? ''}',
          ].join('\n'),
        ),
        trailing: Text(
          review == null ? '쓰기' : '수정',
          style: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.subtitleSize,
            fontWeight: AppText.subtitleWeight,
            color: forest,
          ),
        ),
        onTap: () async {
          if (await showMatchJournal(context, match, selfReview: true) &&
              mounted) {
            await _load();
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return Scaffold(
      appBar: AppBar(title: const Text('경기 후 자기 리뷰')),
      body: widget.memberId.isEmpty
          ? const Center(child: LoginPrompt('로그인 후 이용할 수 있어요.'))
          : _failed
          ? Center(
              child: OutlinedButton(
                onPressed: _load,
                child: const Text('불러오지 못했어요. 다시 시도'),
              ),
            )
          : matches == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('내가 등록하거나 참가한 경기가 끝나면 여기서 쓸 수 있어요. 나만 볼 수 있어요.'),
                const SizedBox(height: 12),
                if (matches.isEmpty) const Text('아직 끝난 경기가 없습니다.'),
                for (final match in matches) _tile(match),
              ],
            ),
    );
  }
}
