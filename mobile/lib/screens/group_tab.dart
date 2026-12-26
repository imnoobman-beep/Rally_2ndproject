import '../theme/app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../design/rally_theme.dart';
import '../services/rally_calendar.dart';
import '../services/group_personal_api.dart';
import '../services/recruitment_api.dart';
import 'club_directory.dart';
import 'club_proximity_screen.dart';
import 'club_proximity_widgets.dart';
import 'group_partner_screen.dart';
import 'group_personal_screen.dart';
import 'group_widgets.dart';
import 'group_nearby_filter.dart';
import 'group_recruitment_card.dart';
import 'recruitment_activity.dart';
import 'recruitment_form.dart';

class GroupTab extends StatefulWidget {
  const GroupTab({
    super.key,
    required this.forest,
    required this.sand,
    this.calendar,
    this.api = const RecruitmentApi(),
  });
  final Color forest, sand;
  final RallyCalendar? calendar;
  final RecruitmentApi api;

  @override
  State<GroupTab> createState() => _GroupTabState();
}

class _GroupTabState extends State<GroupTab> {
  int _tab = 0;
  int _refresh = 0;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _countUnread();
  }

  Future<void> _countUnread() async {
    if (widget.api.guest) return;
    try {
      final count = await GroupPersonalApi(widget.api.transport).unread();
      if (mounted) setState(() => _unread = count);
    } catch (_) {
      // 개수를 못 읽어도 모임 탭은 그대로 쓸 수 있으므로 표시만 유지합니다.
    }
  }

  final Set<int> _visited = {0};

  void _select(int index) {
    if (_tab == index) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = index;
      _visited.add(index);
    });
    _countUnread();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != null && scroll.hasPixels) scroll.jumpTo(0);
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    setState(() => _refresh++);
    _countUnread();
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
                  selectedColor: RallyDesign.lime,
                  backgroundColor: widget.sand,
                  labelStyle: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                    color: _tab == index ? RallyDesign.ink : RallyDesign.text,
                  ),
                  onSelected: (_) => _select(index),
                ),
              ),
            ),
        ],
      ),
      // 파트너 찾기, 관심 목록, 알림은 회원만 쓸 수 있습니다.
      if (!widget.api.guest)
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 4,
          children: [
            if (_tab != 2)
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
              icon: Badge(
                isLabelVisible: _unread > 0,
                label: Text(
                  _unread > 99 ? '99+' : '$_unread',
                  semanticsLabel: '안 읽은 알림 $_unread개',
                ),
                child: const Icon(Icons.notifications_none),
              ),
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
      for (final index in [0, 1, 2])
        if (_visited.contains(index))
          Visibility(
            key: ValueKey('group-section-$index'),
            visible: _tab == index,
            maintainState: true,
            child: index == 2
                ? _RecruitmentList(
                    api: widget.api,
                    active: _tab == index,
                    refresh: _refresh,
                  )
                : ClubDirectory(
                    recruitmentApi: widget.api,
                    mine: index == 0,
                    calendar: widget.calendar,
                    active: _tab == index,
                    refresh: _refresh,
                  ),
          ),
    ],
  );
}

class _RecruitmentList extends StatefulWidget {
  const _RecruitmentList({
    required this.api,
    required this.active,
    required this.refresh,
  });
  final RecruitmentApi api;
  final bool active;
  final int refresh;

  @override
  State<_RecruitmentList> createState() => _RecruitmentListState();
}

class _RecruitmentListState extends State<_RecruitmentList> {
  late Future<List<Recruitment>> _posts = widget.api.list()..ignore();
  late Future<bool> _canWrite = _checkPermission();
  RecruitmentType? _type;
  bool _openOnly = false;
  DateTime? _date;
  int? _maxFee;
  String _query = '';
  NearbyVenueFilter? _nearby;
  int _locationReset = 0;
  final _search = TextEditingController();

  @override
  void didUpdateWidget(covariant _RecruitmentList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        (!oldWidget.active || widget.refresh != oldWidget.refresh)) {
      _reload();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _type = null;
      _openOnly = false;
      _date = null;
      _maxFee = null;
      _nearby = null;
      _locationReset++;
    });
  }

  Future<bool> _checkPermission() async {
    try {
      await ClubApi(widget.api.transport).mine();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _reload() => setState(() {
    _posts = widget.api.list()..ignore();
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
      Row(
        children: [
          Expanded(
            child: Text(
              '모집 및 매칭',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (!widget.api.guest)
            TextButton.icon(
              onPressed: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => GroupPartnerScreen(api: widget.api),
                  ),
                );
                if (mounted) _reload();
              },
              icon: const Icon(Icons.person_search_outlined),
              label: const Text('파트너 찾기'),
            ),
        ],
      ),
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
        controller: _search,
        decoration: InputDecoration(
          suffixIcon: IconButton(
            onPressed: _clearFilters,
            tooltip: '모집 필터 초기화',
            icon: const Icon(Icons.clear),
          ),
          labelText: '제목, 장소 또는 동호회 검색',
          prefixIcon: const Icon(Icons.search),
          border: const OutlineInputBorder(),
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
        key: ValueKey(_locationReset),
        value: _nearby,
        onChanged: (value) => setState(() => _nearby = value),
      ),
      ExpansionTile(
        // 없으면 바깥 목록이 저장한 스크롤 위치를 펼침 상태로 잘못 읽습니다.
        key: const PageStorageKey('recruitment-filters'),
        tilePadding: EdgeInsets.zero,
        title: const Text('일정 및 참가비 필터'),
        children: [
          if (_date case final date?)
            InputChip(
              label: Text(groupDay(date)),
              onDeleted: () => setState(() => _date = null),
            )
          else
            TextButton(onPressed: _pickDate, child: const Text('활동 날짜 선택')),
          DropdownButtonFormField<int>(
            key: ValueKey(_maxFee),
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
          // 신청할 수 있는 글을 먼저 보여주고, 그 안에서 거리나 날짜순으로 둡니다.
          int closed(Recruitment post) =>
              post.state == RecruitmentState.open ? 0 : 1;
          filtered.sort((a, b) {
            final byState = closed(a).compareTo(closed(b));
            if (byState != 0) return byState;
            return nearby == null
                ? a.startsAt.compareTo(b.startsAt)
                : a.venueInfo!
                      .distanceKm(nearby.origin)
                      .compareTo(b.venueInfo!.distanceKm(nearby.origin));
          });
          if (filtered.isEmpty) {
            return Column(
              children: [
                GroupEmpty(
                  posts.isEmpty ? '아직 등록된 모집 글이 없습니다.' : '조건에 맞는 모집 글이 없습니다.',
                ),
                if (posts.isNotEmpty)
                  TextButton(
                    onPressed: _clearFilters,
                    child: const Text('필터 초기화'),
                  ),
              ],
            );
          }
          return Column(
            children: [
              for (final post in filtered)
                GroupRecruitmentCard(
                  post: post,
                  distanceKm: nearby == null
                      ? null
                      : post.venueInfo?.distanceKm(nearby.origin),
                  onOpen: () => _open(post.id),
                ),
            ],
          );
        },
      ),
    ],
  );

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = _date;
    final value = await showDatePicker(
      context: context,
      initialDate: selected == null || selected.isBefore(today)
          ? today
          : selected,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (mounted && value != null) setState(() => _date = value);
  }
}
