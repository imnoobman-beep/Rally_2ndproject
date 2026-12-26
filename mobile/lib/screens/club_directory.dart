import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_venue.dart';
import '../services/proximity/club_proximity_api.dart';
import '../services/recruitment_api.dart';
import '../services/rally_calendar.dart';
import 'club_detail.dart';
import 'club_directory_card.dart';
import 'club_directory_map.dart';
import 'club_editor.dart';
import 'club_proximity_screen.dart';
import 'club_proximity_widgets.dart';
import 'group_my_activity.dart';
import 'joint_activity_section.dart';
import 'group_widgets.dart';
import 'group_nearby_filter.dart';

class ClubDirectory extends StatefulWidget {
  const ClubDirectory({
    super.key,
    required this.recruitmentApi,
    required this.mine,
    this.calendar,
    this.active = true,
    this.refresh = 0,
  });
  final RecruitmentApi recruitmentApi;
  final RallyCalendar? calendar;
  final bool mine, active;
  final int refresh;

  @override
  State<ClubDirectory> createState() => _ClubDirectoryState();
}

class _ClubDirectoryState extends State<ClubDirectory> {
  late final _api = ClubApi(widget.recruitmentApi.transport);
  final _name = TextEditingController();
  final _region = TextEditingController();
  late Future<List<Club>> _clubs = _fetch()..ignore();
  bool _filtersOpen = false;
  bool _recruiting = false;
  int _day = 0;
  int? _maxFee;
  String _sort = '', _period = '';
  NearbyVenueFilter? _nearby;
  int _locationReset = 0;

  @override
  void didUpdateWidget(covariant ClubDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        (!oldWidget.active || widget.refresh != oldWidget.refresh)) {
      _reload();
    }
  }

  void _clearFilters() {
    _name.clear();
    _region.clear();
    _day = 0;
    _period = '';
    _maxFee = null;
    _sort = '';
    _recruiting = false;
    _nearby = null;
    _locationReset++;
    _reload();
  }

  @override
  void dispose() {
    _name.dispose();
    _region.dispose();
    super.dispose();
  }

  Future<List<Club>> _fetch() => widget.mine
      ? _api.mine()
      : _api.search(
          name: _name.text.trim(),
          region: _region.text.trim(),
          day: _day,
          period: _period,
          maxFee: _maxFee,
          recruiting: _recruiting,
          sort: _sort,
        );

  void _reload() {
    final clubs = _fetch();
    // A fast failure can arrive before the next build attaches FutureBuilder.
    clubs.ignore();
    setState(() {
      _clubs = clubs;
    });
  }

  Future<void> _open(int id, {bool schedule = false}) async {
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        builder: (_) => ClubDetailScreen(
          id: id,
          recruitmentApi: widget.recruitmentApi,
          showPublicProfile: !widget.mine,
          showSchedule: schedule,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _create() async {
    Club? created;
    final saved = await Navigator.of(context).push<bool>(
      glassPopupRoute(
        context,
        builder: (_) => ClubEditor(
          entry: ClubEntry.club,
          venueSearch: GroupVenueSearch(
            client: widget.recruitmentApi.transport.client,
            baseUrl: widget.recruitmentApi.transport.baseUrl,
          ),
          save: (values) async {
            created = await _api.save(values);
          },
        ),
      ),
    );
    if (!mounted) return;
    if (saved != true) {
      _reload();
      return;
    }
    if (created case final club?) await _open(club.id);
  }

  Future<void> _openMyActivity() async {
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        builder: (_) => GroupMyActivity(
          api: widget.recruitmentApi,
          calendar: widget.calendar,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openProximity(Club club) async {
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        builder: (_) => ClubProximityScreen(
          api: ClubProximityApi(widget.recruitmentApi.transport, club.id),
          clubName: club.name,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Widget _resumeActivity({Set<int> excludeClubIds = const {}}) =>
      ClubActivityResumeBanner(
        transport: widget.recruitmentApi.transport,
        excludeClubIds: excludeClubIds,
        onOpen: (owner) async {
          await Navigator.of(context).push<void>(
            glassPopupRoute(
              context,
              builder: (_) =>
                  ClubProximityScreen(api: owner.api, clubName: owner.clubName),
            ),
          );
          if (mounted) _reload();
        },
      );

  bool _supportsEntry(Club club) =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      (club.membership == ClubMembership.owner ||
          club.membership == ClubMembership.member);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!widget.mine) ...[
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                onSubmitted: (_) => _reload(),
                decoration: InputDecoration(
                  labelText: '동호회명 또는 체육관명',
                  hintText: '장소 주소도 검색 가능',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    onPressed: _reload,
                    tooltip: '검색',
                    icon: const Icon(Icons.arrow_forward),
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            IconButton(
              onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
              icon: Icon(_filtersOpen ? Icons.expand_less : Icons.tune),
              tooltip: '동호회 필터',
            ),
          ],
        ),
        NearbyVenueControl(
          key: ValueKey(_locationReset),
          value: _nearby,
          onChanged: (value) => setState(() => _nearby = value),
        ),
        if (_filtersOpen)
          Padding(padding: const EdgeInsets.only(top: 12), child: _filters()),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _clearFilters,
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: const Text('필터 초기화'),
          ),
        ),
      ],
      const SizedBox(height: 10),
      GroupLoad(
        future: _clubs,
        retry: _reload,
        unavailableHeader: widget.mine ? _resumeActivity() : null,
        builder: (allClubs) {
          final nearby = _nearby;
          final clubs = nearby == null
              ? allClubs
              : (allClubs
                    .where((club) => nearby.includes(club.venueInfo))
                    .toList()
                  ..sort(
                    (a, b) => a.venueInfo!
                        .distanceKm(nearby.origin)
                        .compareTo(b.venueInfo!.distanceKm(nearby.origin)),
                  ));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.mine
                          ? '내 동호회 · ${clubs.length}개'
                          : '검색 결과 ${clubs.length}개',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (widget.mine)
                    IconButton(
                      onPressed: _reload,
                      tooltip: '동호회 새로고침',
                      icon: const Icon(Icons.refresh),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: clubs.any((c) => c.venueInfo != null)
                          ? () async {
                              await Navigator.of(context).push<void>(
                                glassPopupRoute(
                                  context,
                                  builder: (_) => ClubDirectoryMap(
                                    clubs: clubs,
                                    origin: nearby?.origin,
                                    onOpen: (club) => _open(club.id),
                                  ),
                                ),
                              );
                              if (mounted) _reload();
                            }
                          : null,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('지도 보기'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (widget.mine)
                _resumeActivity(
                  excludeClubIds: {
                    for (final club in clubs)
                      if (_supportsEntry(club)) club.id,
                  },
                ),
              clubs.isEmpty
                  ? GroupEmpty(
                      widget.mine ? '소속된 동호회가 없습니다.' : '조건에 맞는 동호회가 없습니다.',
                      icon: Icons.groups_outlined,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final club in clubs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: widget.mine
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      MyClubCard(
                                        key: ValueKey('my-club-${club.id}'),
                                        club: club,
                                        onOpen: () => _open(club.id),
                                        onSchedule: () =>
                                            _open(club.id, schedule: true),
                                      ),
                                      if (_supportsEntry(club))
                                        ClubProximityEntry(
                                          api: ClubProximityApi(
                                            widget.recruitmentApi.transport,
                                            club.id,
                                          ),
                                          clubName: club.name,
                                          compact: true,
                                          onlyRunning: false,
                                          margin: const EdgeInsets.only(top: 8),
                                          onOpen: () => _openProximity(club),
                                        ),
                                    ],
                                  )
                                : DiscoveryClubCard(
                                    key: ValueKey('discovery-club-${club.id}'),
                                    club: club,
                                    distanceKm: nearby == null
                                        ? null
                                        : club.venueInfo?.distanceKm(
                                            nearby.origin,
                                          ),
                                    onOpen: () => _open(club.id),
                                  ),
                          ),
                      ],
                    ),
              if (widget.mine) ...[
                if (clubs.isNotEmpty)
                  JointActivitySection(
                    key: ValueKey(_clubs),
                    transport: widget.recruitmentApi.transport,
                    recruitmentApi: widget.recruitmentApi,
                    title: '최근 함께 운동한 회원',
                    people: 2,
                    sessions: 0,
                  ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _openMyActivity,
                      icon: const Icon(Icons.history),
                      label: const Text('내 모임 활동'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _create,
                      icon: const Icon(Icons.add),
                      label: const Text('동호회 개설'),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    ],
  );

  static InputDecoration _filterField(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());

  Widget _filters() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      TextField(
        controller: _region,
        decoration: _filterField('활동 지역'),
        onSubmitted: (_) => _reload(),
      ),
      DropdownButtonFormField<int>(
        key: ValueKey('day-$_day'),
        initialValue: _day,
        decoration: _filterField('활동 요일'),
        items: [
          const DropdownMenuItem(value: 0, child: Text('전체')),
          for (var i = 0; i < clubWeekdays.length; i++)
            DropdownMenuItem(value: i + 1, child: Text('${clubWeekdays[i]}요일')),
        ],
        onChanged: (value) {
          _day = value!;
          _reload();
        },
      ),
      DropdownButtonFormField<String>(
        key: ValueKey('period-$_period'),
        initialValue: _period,
        decoration: _filterField('활동 시간대'),
        items: [
          for (final item in clubPeriods.entries)
            DropdownMenuItem(value: item.key, child: Text(item.value)),
        ],
        onChanged: (value) {
          _period = value!;
          _reload();
        },
      ),
      DropdownButtonFormField<int>(
        key: ValueKey('fee-$_maxFee'),
        initialValue: _maxFee ?? -1,
        decoration: _filterField('월 회비 상한'),
        items: [
          const DropdownMenuItem(value: -1, child: Text('전체')),
          for (final fee in [0, 20000, 50000, 100000])
            DropdownMenuItem(
              value: fee,
              child: Text(fee == 0 ? '무료' : '${groupFee(fee)} 이하'),
            ),
        ],
        onChanged: (value) {
          _maxFee = value == -1 ? null : value;
          _reload();
        },
      ),
      DropdownButtonFormField<String>(
        key: ValueKey('sort-$_sort'),
        initialValue: _sort,
        decoration: _filterField('정렬'),
        items: const [
          DropdownMenuItem(value: '', child: Text('이름순')),
          DropdownMenuItem(value: 'members', child: Text('회원 수순')),
          DropdownMenuItem(value: 'newest', child: Text('신규 등록순')),
        ],
        onChanged: (value) {
          _sort = value!;
          _reload();
        },
      ),
      SwitchListTile(
        title: const Text('회원 모집 중인 동호회만'),
        contentPadding: EdgeInsets.zero,
        value: _recruiting,
        onChanged: (value) {
          _recruiting = value;
          _reload();
        },
      ),
    ],
  );
}
