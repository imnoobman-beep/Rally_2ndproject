import 'package:material_ui/material_ui.dart';

import '../services/activity_link_api.dart';
import '../services/group_client.dart';
import '../services/recruitment_api.dart';
import '../widgets/glass_popup.dart';
import 'club_detail.dart';
import 'group_recruitment_card.dart';
import 'group_widgets.dart';
import 'recruitment_activity.dart';

/// 한 구장의 리뷰와, 그곳에서 활동하는 공개 동호회·모집. 비회원도 볼 수 있습니다.
class GroupVenueScreen extends StatefulWidget {
  const GroupVenueScreen({super.key, required this.api, required this.place});
  final RecruitmentApi api;
  final PlaceQuery place;

  @override
  State<GroupVenueScreen> createState() => _GroupVenueScreenState();
}

class _GroupVenueScreenState extends State<GroupVenueScreen> {
  late Future<PlaceActivity> _data = _fetch();

  Future<PlaceActivity> _fetch() async {
    if (!widget.place.searchable) {
      throw const GroupRequestException('주소나 위치가 없는 장소라 같은 구장인지 확인할 수 없습니다.');
    }
    return ActivityLinkApi(widget.api.transport).place(widget.place);
  }

  void _reload() {
    final next = _fetch()..ignore();
    setState(() {
      _data = next;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(glassPopupRoute(context, builder: (_) => page));
    if (mounted) _reload();
  }

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(title: const Text('구장 정보')),
    body: SafeArea(
      child: GroupLoad(
        future: _data,
        retry: _reload,
        builder: (data) => ListView(
          shrinkWrap: isInGlassPopup(context),
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.place.name,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (widget.place.address.isNotEmpty) Text(widget.place.address),
            _title(
              data.reviews.isEmpty
                  ? '구장 리뷰'
                  : '구장 리뷰 ${data.reviews.length}개 · 평균 ${data.average.toStringAsFixed(1)}점',
            ),
            if (data.reviews.isEmpty) const Text('아직 작성된 리뷰가 없습니다.'),
            for (final review in data.reviews) PlaceReviewTile(review: review),
            _title('활동하는 동호회'),
            if (data.clubs.isEmpty) const Text('이 장소의 공개 동호회가 없습니다.'),
            for (final club in data.clubs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.groups_outlined),
                title: Text(club.name),
                subtitle: Text('${club.schedule} · 회원 ${club.memberCount}명'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(
                  ClubDetailScreen(id: club.id, recruitmentApi: widget.api),
                ),
              ),
            _title('모집'),
            if (data.recruitments.isEmpty) const Text('이 장소의 예정된 모집이 없습니다.'),
            for (final post in data.recruitments)
              GroupRecruitmentCard(
                post: post,
                onOpen: () => _open(
                  RecruitmentActivityScreen(api: widget.api, id: post.id),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class PlaceReviewTile extends StatelessWidget {
  const PlaceReviewTile({super.key, required this.review, this.onDelete});
  final PlaceReview review;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      '${'★' * review.rating}${'☆' * (5 - review.rating)}',
      semanticsLabel: '5점 만점에 ${review.rating}점',
    ),
    subtitle: Text(
      [
        review.content,
        [
          review.mine ? '내 리뷰' : review.author,
          review.fromEvent ? '모임 참가' : '경기 참가',
          if (review.createdAt case final at?) groupDay(at),
        ].join(' · '),
      ].join('\n'),
    ),
    trailing: onDelete == null
        ? null
        : IconButton(
            tooltip: '리뷰 삭제',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline),
          ),
  );
}

/// 출석이 확인된 모임 참가자가 쓰는 구장 리뷰. 저장하면 true를 돌려줍니다.
class EventReviewSheet extends StatefulWidget {
  const EventReviewSheet({super.key, required this.save});
  final Future<void> Function(int rating, String content) save;

  @override
  State<EventReviewSheet> createState() => _EventReviewSheetState();
}

class _EventReviewSheetState extends State<EventReviewSheet> {
  final _content = TextEditingController();
  int _rating = 5;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final content = _content.text.trim();
    if (content.isEmpty) {
      setState(() => _error = '리뷰 내용을 입력해 주세요.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_rating, content);
      if (mounted) Navigator.pop(context, true);
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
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
          Text('구장 리뷰 쓰기', style: Theme.of(context).textTheme.titleLarge),
          const Text('작성한 리뷰는 이 구장을 찾는 모든 사용자에게 공개됩니다.'),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var value = 1; value <= 5; value++)
                IconButton(
                  tooltip: '$value점',
                  onPressed: _saving
                      ? null
                      : () => setState(() => _rating = value),
                  icon: Icon(
                    value <= _rating
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: Colors.amber,
                    size: 34,
                  ),
                ),
            ],
          ),
          TextField(
            controller: _content,
            enabled: !_saving,
            maxLines: 3,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: '리뷰 내용',
              hintText: '코트 바닥, 조명, 주차, 냉난방 등을 남겨 주세요.',
            ),
          ),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: const Text('리뷰 등록하기'),
          ),
        ],
      ),
    ),
  );
}
