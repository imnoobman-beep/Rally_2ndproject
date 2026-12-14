import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/recruitment_api.dart';
import 'club_detail.dart';
import 'club_editor.dart';
import 'group_my_activity.dart';
import 'group_widgets.dart';

class ClubDirectory extends StatefulWidget {
  const ClubDirectory({
    super.key,
    required this.recruitmentApi,
    required this.mine,
  });
  final RecruitmentApi recruitmentApi;
  final bool mine;

  @override
  State<ClubDirectory> createState() => _ClubDirectoryState();
}

class _ClubDirectoryState extends State<ClubDirectory> {
  late final _api = ClubApi(widget.recruitmentApi.transport);
  final _name = TextEditingController();
  final _region = TextEditingController();
  late Future<List<Club>> _clubs = _fetch();
  bool _filtersOpen = false;
  bool _recruiting = false;
  int _day = 0;
  int? _maxFee;
  String _sort = '', _period = '';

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

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            ClubDetailScreen(id: id, recruitmentApi: widget.recruitmentApi),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _create() async {
    Club? created;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ClubEditor(
          entry: ClubEntry.club,
          save: (values) async {
            created = await _api.save(values);
          },
        ),
      ),
    );
    if (!mounted || saved != true) return;
    if (created case final club?) await _open(club.id);
  }

  Future<void> _openMyActivity() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GroupMyActivity(api: widget.recruitmentApi),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.mine)
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _openMyActivity,
              icon: const Icon(Icons.history),
              label: const Text('내 모임 활동'),
            ),
            FilledButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('동호회 개설'),
            ),
          ],
        )
      else ...[
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                onSubmitted: (_) => _reload(),
                decoration: InputDecoration(
                  labelText: '동호회명 또는 체육관명',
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
        if (_filtersOpen) _filters(),
      ],
      const SizedBox(height: 10),
      GroupLoad(
        future: _clubs,
        retry: _reload,
        builder: (clubs) => clubs.isEmpty
            ? GroupEmpty(
                widget.mine ? '소속된 동호회가 없습니다.' : '조건에 맞는 동호회가 없습니다.',
                icon: Icons.groups_outlined,
              )
            : Column(
                children: [
                  for (final club in clubs)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        leading: const CircleAvatar(
                          child: Icon(Icons.groups_outlined),
                        ),
                        title: Text(
                          club.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          [
                            '${club.region} · ${club.venue}',
                            '${club.schedule} · ${club.memberCount}명',
                            if (widget.mine) club.membership.label,
                            if (club.monthlyFee case final fee?)
                              '월 회비 ${groupFee(fee)}',
                            if (!widget.mine && club.recruiting) '회원 모집 중',
                            if (club.nextEventAt case final next?)
                              '다음 모임 ${groupDate(context, next)}',
                          ].join('\n'),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(club.id),
                      ),
                    ),
                ],
              ),
      ),
    ],
  );

  Widget _filters() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _region,
        decoration: const InputDecoration(labelText: '활동 지역'),
        onSubmitted: (_) => _reload(),
      ),
      DropdownButtonFormField<int>(
        initialValue: _day,
        decoration: const InputDecoration(labelText: '활동 요일'),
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
        initialValue: _period,
        decoration: const InputDecoration(labelText: '활동 시간대'),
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
        initialValue: _maxFee ?? -1,
        decoration: const InputDecoration(labelText: '월 회비 상한'),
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
        initialValue: _sort,
        decoration: const InputDecoration(labelText: '정렬'),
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
