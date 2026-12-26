import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';

class VenueReviewWriterSheet extends StatefulWidget {
  final Color forestColor;
  final dynamic match;
  final String userId;
  final VoidCallback onSubmitted;

  const VenueReviewWriterSheet({
    super.key,
    required this.forestColor,
    required this.match,
    required this.userId,
    required this.onSubmitted,
  });

  @override
  State<VenueReviewWriterSheet> createState() => _VenueReviewWriterSheetState();
}

class _VenueReviewWriterSheetState extends State<VenueReviewWriterSheet> {
  int _rating = 5;
  final TextEditingController _contentCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.match['locationName'] ?? ''} 리뷰 작성',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontFamily: AppText.family,
                fontSize: AppText.titleSize,
                fontWeight: AppText.titleWeight,
                color: RallyDesign.green,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '지정된 경기 종료 시간이 지난 구장 후기입니다. 다른 회원들도 함께 열람합니다.',
              style: TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.detailSize,
                fontWeight: AppText.detailWeight,
                color: RallyDesign.muted,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (idx) {
                final val = idx + 1;
                return IconButton(
                  onPressed: () => setState(() => _rating = val),
                  icon: Icon(
                    val <= _rating
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: Colors.amber,
                    size: 34,
                  ),
                );
              }),
            ),
            TextField(
              controller: _contentCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '리뷰 내용',
                hintText: '코트 바닥, 조명, 주차, 냉난방 등 구장 후기를 남겨주세요.',
                filled: true,
                fillColor: RallyDesign.surface,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: RallyDesign.lime,
                foregroundColor: RallyDesign.ink,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _submitting
                  ? null
                  : () async {
                      if (_contentCtrl.text.trim().isEmpty) return;
                      setState(() => _submitting = true);
                      final res = await MatchApi.submitReview(
                        matchId: (widget.match['id'] as num).toInt(),
                        memberId: widget.userId,
                        rating: _rating,
                        content: _contentCtrl.text.trim(),
                      );
                      if (!context.mounted) return;
                      if (res['ok'] != true) {
                        setState(() => _submitting = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res['message'] ?? '저장에 실패했습니다.'),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(context);
                      widget.onSubmitted();
                    },
              child: const Text(
                '리뷰 등록하기',
                style: TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VenueReviewListSection extends StatelessWidget {
  final Color forestColor;
  final Color sandColor;
  final List<dynamic> reviews;
  final TextEditingController keywordCtrl;
  final VoidCallback onSearch;

  const VenueReviewListSection({
    super.key,
    required this.forestColor,
    required this.sandColor,
    required this.reviews,
    required this.keywordCtrl,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    final avg = reviews.isEmpty
        ? 0.0
        : reviews
                  .map((r) => (r['rating'] as num?)?.toDouble() ?? 0.0)
                  .reduce((a, b) => a + b) /
              reviews.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: keywordCtrl,
                decoration: const InputDecoration(
                  hintText: '구장명 또는 주소로 리뷰 검색...',
                  filled: true,
                  fillColor: RallyDesign.surface,
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => onSearch(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: forestColor,
                foregroundColor: Colors.white,
              ),
              onPressed: onSearch,
              child: const Text('조회'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          color: sandColor,
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.star_rounded, color: Colors.amber, size: 28),
                const SizedBox(width: 6),
                Text(
                  '${avg.toStringAsFixed(1)} / 5.0',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.subtitleSize,
                    fontWeight: AppText.subtitleWeight,
                    color: RallyDesign.green,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '(전체 리뷰 ${reviews.length}개)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            '회원들이 남긴 배드민턴장 리뷰',
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.subtitleSize,
              fontWeight: AppText.subtitleWeight,
              color: RallyDesign.green,
            ),
          ),
        ),
        if (reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('등록된 구장 리뷰가 아직 없습니다. 경기 종료 후 리뷰를 남겨보세요.'),
          )
        else
          ...reviews.map((r) {
            final stars = (r['rating'] as num?)?.toInt() ?? 5;
            return Card(
              color: sandColor,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${r['locationName'] ?? ''} [${r['venueType'] ?? '체육관'}]',
                            style: TextStyle(
                              fontFamily: AppText.family,
                              fontSize: AppText.itemSize,
                              fontWeight: AppText.itemWeight,
                              color: RallyDesign.green,
                            ),
                          ),
                        ),
                        Row(
                          children: List.generate(
                            5,
                            (i) => Icon(
                              i < stars
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: Colors.amber,
                              size: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '작성자: ${r['authorName'] ?? r['memberId'] ?? ''} · ${r['createdAt'] ?? ''}',
                      style: const TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.detailSize,
                        fontWeight: AppText.detailWeight,
                        color: RallyDesign.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text((r['content'] ?? '').toString()),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
