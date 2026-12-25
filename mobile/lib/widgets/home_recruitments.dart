import 'package:material_ui/material_ui.dart';

import '../screens/group_widgets.dart';
import '../screens/recruitment_activity.dart';
import '../services/recruitment_api.dart';
import '../theme.dart';

/// 지금 신청할 수 있는 모집을 가까운 날짜순으로 보여줍니다.
class HomeRecruitments extends StatefulWidget {
  const HomeRecruitments({
    super.key,
    required this.api,
    required this.active,
    required this.onSeeAll,
  });

  final RecruitmentApi api;
  final bool active;
  final VoidCallback onSeeAll;

  @override
  State<HomeRecruitments> createState() => _HomeRecruitmentsState();
}

class _HomeRecruitmentsState extends State<HomeRecruitments> {
  static const _shown = 3;
  late Future<List<Recruitment>> _posts = widget.api.list()..ignore();
  RecruitmentType? _type;

  @override
  void didUpdateWidget(HomeRecruitments oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _reload();
  }

  void _reload() {
    final posts = widget.api.list()..ignore();
    setState(() {
      _posts = posts;
    });
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecruitmentActivityScreen(api: widget.api, id: id),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '지금 모집 중',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: RallyColors.muted,
                  padding: EdgeInsets.zero,
                ),
                onPressed: widget.onSeeAll,
                child: const Text('전체 보기'),
              ),
            ],
          ),
          GroupLoad(future: _posts, retry: _reload, builder: _list),
        ],
      ),
    ),
  );

  Widget _list(List<Recruitment> posts) {
    final now = DateTime.now();
    final open =
        posts
            .where(
              (post) =>
                  post.state == RecruitmentState.open &&
                  post.startsAt.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    if (open.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(0, 8, 0, 18),
        child: Text(
          '지금 신청할 수 있는 모집이 없어요. 새 글이 올라오면 여기에 보여요.',
          style: TextStyle(color: RallyColors.muted),
        ),
      );
    }
    final types = {for (final post in open) post.type};
    final type = types.contains(_type) ? _type : null;
    final visible = open
        .where((post) => type == null || post.type == type)
        .take(_shown)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (types.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in [
                  null,
                  ...RecruitmentType.values.where(types.contains),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _TypeButton(
                      label: option?.label ?? '전체',
                      selected: type == option,
                      onTap: () => setState(() => _type = option),
                    ),
                  ),
              ],
            ),
          ),
        for (final (index, post) in visible.indexed) ...[
          if (index > 0) const Divider(height: 1),
          _RecruitmentRow(post: post, onOpen: () => _open(post.id)),
        ],
      ],
    );
  }
}

// 웹에서 한글 글꼴이 늦게 도착하면 ChoiceChip은 너비를 다시 재지 않아 글자가
// 잘립니다. 글자 크기에 맞춰 다시 배치되는 단순한 버튼을 씁니다.
class _TypeButton extends StatelessWidget {
  const _TypeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? RallyColors.ink : RallyColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? RallyColors.ink : RallyColors.line,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : RallyColors.ink,
            ),
          ),
        ),
      ),
    ),
  );
}

class _RecruitmentRow extends StatelessWidget {
  const _RecruitmentRow({required this.post, required this.onOpen});

  final Recruitment post;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final at = post.startsAt;
    final left = (post.capacity - post.approved).clamp(0, post.capacity);
    const small = TextStyle(fontSize: 13, color: RallyColors.muted);
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 58,
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: RallyColors.ground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    '${at.month}.${at.day} ${'월화수목금토일'[at.weekday - 1]}',
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12,
                      color: RallyColors.muted,
                    ),
                  ),
                  Text(
                    '${at.hour.toString().padLeft(2, '0')}:'
                    '${at.minute.toString().padLeft(2, '0')}',
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          post.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        groupFee(post.fee),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    post.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: small,
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      if (post.capacity <= 8) ...[
                        ExcludeSemantics(
                          child: Row(
                            children: [
                              for (var i = 0; i < post.capacity; i++)
                                Container(
                                  width: 14,
                                  height: 5,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    color: i < post.approved
                                        ? RallyColors.accent
                                        : const Color(0xffd3d4d2),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        '$left자리',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: RallyColors.accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          post.type.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small,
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
    );
  }
}
