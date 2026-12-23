import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/recruitment_api.dart';
import 'club_directory.dart';
import 'club_proximity_screen.dart';
import 'club_proximity_widgets.dart';
import 'group_partner_screen.dart';
import 'group_personal_screen.dart';
import 'group_widgets.dart';
import 'group_nearby_filter.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class GroupTab extends StatefulWidget {
  const GroupTab({
    super.key,
    required this.forest,
    required this.sand,
    this.api = const RecruitmentApi(),
  });
  final Color forest, sand;
  final RecruitmentApi api;

  @override
  State<GroupTab> createState() => _GroupTabState();
}

class _GroupTabState extends State<GroupTab> {
  int _tab = 0;

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (final (index, label) in ['MY 동호회', '동호회 찾기', '모집'].indexed)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 6),
                child: ChoiceChip(
                  label: Center(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  showCheckmark: false,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  selected: _tab == index,
                  selectedColor: widget.forest,
                  backgroundColor: widget.sand,
                  labelStyle: TextStyle(
                    color: _tab == index ? Colors.white : widget.forest,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) => setState(() => _tab = index),
                ),
              ),
            ),
        ],
      ),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 4,
        children: [
          TextButton.icon(
            onPressed: () => _open(GroupPartnerScreen(api: widget.api)),
            icon: const Icon(Icons.person_search_outlined),
            label: const Text('파트너 찾기'),
          ),
          TextButton.icon(
            onPressed: () => _open(GroupFavoritesScreen(api: widget.api)),
            icon: const Icon(Icons.bookmark_border),
            label: const Text('관심 목록'),
          ),
          TextButton.icon(
            onPressed: () => _open(GroupInboxScreen(api: widget.api)),
            icon: const Icon(Icons.notifications_none),
            label: const Text('알림'),
          ),
        ],
      ),
      const SizedBox(height: 14),
      if (_tab != 0)
        ClubActivityResumeBanner(
          transport: widget.api.transport,
          onOpen: (owner) => _open(
            ClubProximityScreen(api: owner.api, clubName: owner.clubName),
          ),
        ),
      if (_tab == 2)
        _RecruitmentList(api: widget.api, forest: widget.forest)
      else
        ClubDirectory(
          key: ValueKey(_tab),
          recruitmentApi: widget.api,
          mine: _tab == 0,
        ),
    ],
  );
}

class _RecruitmentList extends StatefulWidget {
  const _RecruitmentList({required this.api, required this.forest});
  final RecruitmentApi api;
  final Color forest;

  @override
  State<_RecruitmentList> createState() => _RecruitmentListState();
}

class _RecruitmentListState extends State<_RecruitmentList> {
  late Future<List<Recruitment>> _posts = widget.api.list();
  late Future<bool> _canWrite = _checkPermission();
  RecruitmentType? _type;
  bool _openOnly = false;
  DateTime? _date;
  int? _maxFee;
  String _query = '';
  NearbyVenueFilter? _nearby;

  Future<bool> _checkPermission() async {
    try {
      await ClubApi(widget.api.transport).mine();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _reload() => setState(() {
    _posts = widget.api.list();
    _canWrite = _checkPermission();
  });

  Future<void> _create() async {
    await Navigator.of(context).push<Recruitment>(
      MaterialPageRoute(builder: (_) => RecruitmentForm(api: widget.api)),
    );
    if (mounted) _reload();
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FutureBuilder<bool>(
        future: _canWrite,
        builder: (context, snapshot) =>
            snapshot.connectionState == ConnectionState.done &&
                snapshot.data == true
            ? Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: const Text('모집 글 작성'),
                ),
              )
            : const SizedBox.shrink(),
      ),
      const SizedBox(height: 8),
      TextField(
        decoration: const InputDecoration(
          labelText: '제목, 장소 또는 동호회 검색',
          prefixIcon: Icon(Icons.search),
          border: OutlineInputBorder(),
        ),
        onChanged: (value) =>
            setState(() => _query = value.trim().toLowerCase()),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        children: [
          ChoiceChip(
            label: const Text('전체'),
            selected: _type == null,
            onSelected: (_) => setState(() => _type = null),
          ),
          for (final type in RecruitmentType.values)
            ChoiceChip(
              label: Text(type.label),
              selected: _type == type,
              onSelected: (value) =>
                  setState(() => _type = value ? type : null),
            ),
          FilterChip(
            label: const Text('모집 중만'),
            selected: _openOnly,
            onSelected: (value) => setState(() => _openOnly = value),
          ),
        ],
      ),
      NearbyVenueControl(
        value: _nearby,
        onChanged: (value) => setState(() => _nearby = value),
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('일정 및 참가비 필터'),
        children: [
          if (_date case final date?)
            InputChip(
              label: Text(
                MaterialLocalizations.of(context).formatCompactDate(date),
              ),
              onDeleted: () => setState(() => _date = null),
            )
          else
            TextButton(onPressed: _pickDate, child: const Text('활동 날짜 선택')),
          DropdownButtonFormField<int>(
            initialValue: _maxFee ?? -1,
            decoration: const InputDecoration(labelText: '참가비 상한'),
            items: [
              const DropdownMenuItem(value: -1, child: Text('전체')),
              for (final fee in [0, 5000, 10000, 20000])
                DropdownMenuItem(
                  value: fee,
                  child: Text(fee == 0 ? '무료' : '${groupFee(fee)} 이하'),
                ),
            ],
            onChanged: (value) =>
                setState(() => _maxFee = value == -1 ? null : value),
          ),
        ],
      ),
      GroupLoad(
        future: _posts,
        retry: _reload,
        builder: (posts) {
          final nearby = _nearby;
          final filtered = posts
              .where(
                (post) =>
                    (_type == null || post.type == _type) &&
                    (!_openOnly || post.state == RecruitmentState.open) &&
                    (_date == null ||
                        DateUtils.isSameDay(_date, post.startsAt)) &&
                    (_maxFee == null || post.fee <= _maxFee!) &&
                    (nearby == null || nearby.includes(post.venueInfo)) &&
                    '${post.title} ${post.location} ${post.venueInfo?.address ?? ''} ${post.clubName ?? ''}'
                        .toLowerCase()
                        .contains(_query),
              )
              .toList();
          if (nearby != null) {
            filtered.sort(
              (a, b) => a.venueInfo!
                  .distanceKm(nearby.origin)
                  .compareTo(b.venueInfo!.distanceKm(nearby.origin)),
            );
          }
          if (filtered.isEmpty) {
            return GroupEmpty(
              posts.isEmpty ? '아직 등록된 모집 글이 없습니다.' : '조건에 맞는 모집 글이 없습니다.',
            );
          }
          return Column(
            children: [
              for (final post in filtered)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    title: Text(
                      post.title,
                      style: TextStyle(
                        color: widget.forest,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      [
                        '${post.type.label} · ${post.state.label}',
                        '${post.location} · ${groupDate(context, post.startsAt)}'
                            '${nearby == null ? '' : ' · ${post.venueInfo!.distanceKm(nearby.origin).toStringAsFixed(1)}km'}',
                        '${post.clubName ?? post.author ?? '작성자 미등록'} · ${post.approved}/${post.capacity}명 · ${groupFee(post.fee)}',
                        '마감 ${groupDate(context, post.deadline)}',
                      ].join('\n'),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(post.id),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final value = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (mounted && value != null) setState(() => _date = value);
  }
}
