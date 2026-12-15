import 'package:material_ui/material_ui.dart';

import '../services/club_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import '../services/group_competition_api.dart';
import 'group_widgets.dart';

class GroupCompetitionScreen extends StatefulWidget {
  const GroupCompetitionScreen({super.key, required this.transport});
  final GroupClient transport;

  @override
  State<GroupCompetitionScreen> createState() => _GroupCompetitionScreenState();
}

class _GroupCompetitionScreenState extends State<GroupCompetitionScreen> {
  late final _api = GroupCompetitionApi(widget.transport);
  late Future<List<CompetitionHeader>> _list = _api.list();

  void _reload() {
    final list = _api.list()..ignore();
    setState(() {
      _list = list;
    });
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _CompetitionDetailScreen(api: _api, id: id),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _create() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => _CompetitionEditor(api: _api)),
    );
    if (mounted && id != null) await _open(id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('동호회 교류전·리그')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('대회 등록'),
            ),
          ),
          GroupLoad(
            future: _list,
            retry: _reload,
            builder: (items) => Column(
              children: [
                if (items.isEmpty) const GroupEmpty('참가하거나 초대받은 대회가 없습니다.'),
                for (final item in items)
                  Card(
                    child: ListTile(
                      title: Text(item.title),
                      subtitle: Text(
                        '${item.kind.label} · ${item.state.label}\n${item.hostName} · ${groupDate(context, item.startsAt)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(item.id),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CompetitionDetailScreen extends StatefulWidget {
  const _CompetitionDetailScreen({required this.api, required this.id});
  final GroupCompetitionApi api;
  final int id;

  @override
  State<_CompetitionDetailScreen> createState() =>
      _CompetitionDetailScreenState();
}

class _CompetitionDetailScreenState extends State<_CompetitionDetailScreen> {
  late Future<CompetitionDetail> _data = widget.api.detail(widget.id);
  bool _busy = false;
  String? _error;

  void _reload() {
    final data = widget.api.detail(widget.id)..ignore();
    setState(() {
      _data = data;
      _error = null;
    });
  }

  Future<void> _change(Future<CompetitionDetail> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await action();
      if (mounted) {
        setState(() {
          _data = Future.value(result);
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite(CompetitionDetail data) async {
    final skip = data.clubs
        .where((club) => club.status != CompetitionInvitation.declined)
        .map((club) => club.id)
        .toSet();
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) =>
            _ClubPicker(api: ClubApi(widget.api.transport), excluded: skip),
      ),
    );
    if (mounted && id != null) {
      await _change(() => widget.api.invite(widget.id, id));
    }
  }

  Future<void> _cancel() async {
    final confirm = await confirmGroupAction(context, '이 대회를 취소할까요?', '대회 취소');
    if (mounted && confirm) await _change(() => widget.api.cancel(widget.id));
  }

  Future<void> _score(
    CompetitionFixture fixture,
    String first,
    String second,
  ) async {
    final scores = await showDialog<(int, int)>(
      context: context,
      builder: (_) =>
          _ScoreEditor(fixture: fixture, first: first, second: second),
    );
    if (mounted && scores != null) {
      await _change(
        () => widget.api.score(widget.id, fixture.id, scores.$1, scores.$2),
      );
    }
  }

  Widget _teamTile(CompetitionDetail data, CompetitionClub club) {
    final forming = data.competition.state == CompetitionState.forming;
    final pending = club.status == CompetitionInvitation.invited;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(club.name),
      subtitle: Text(
        club.id == data.competition.hostClubId ? '주최 동호회' : club.status.label,
      ),
      trailing: forming && pending
          ? Wrap(
              children: [
                if (club.managed) ...[
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _change(
                            () => widget.api.respond(
                              widget.id,
                              club.id,
                              CompetitionInvitation.accepted,
                            ),
                          ),
                    child: const Text('수락'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _change(
                            () => widget.api.respond(
                              widget.id,
                              club.id,
                              CompetitionInvitation.declined,
                            ),
                          ),
                    child: const Text('거절'),
                  ),
                ],
                if (data.manager)
                  IconButton(
                    onPressed: _busy
                        ? null
                        : () => _change(
                            () => widget.api.withdraw(widget.id, club.id),
                          ),
                    tooltip: '초대 회수',
                    icon: const Icon(Icons.close),
                  ),
              ],
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('대회 상세'),
      actions: [
        IconButton(
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
          tooltip: '새로고침',
        ),
      ],
    ),
    body: SafeArea(
      child: GroupLoad(
        future: _data,
        retry: _reload,
        builder: (data) {
          final header = data.competition;
          final forming = header.state == CompetitionState.forming;
          final cancelled = header.state == CompetitionState.cancelled;
          final accepted = data.clubs
              .where((club) => club.status == CompetitionInvitation.accepted)
              .length;
          final occupied = data.clubs
              .where((club) => club.status != CompetitionInvitation.declined)
              .length;
          final pending = data.clubs.any(
            (club) => club.status == CompetitionInvitation.invited,
          );
          final minimum = header.kind == CompetitionKind.exchange ? 2 : 3;
          final maximum = header.kind == CompetitionKind.exchange ? 2 : 6;
          final recorded = data.fixtures.any(
            (fixture) => fixture.firstScore != null,
          );
          final canScore =
              data.manager &&
              !forming &&
              !cancelled &&
              !header.startsAt.isAfter(DateTime.now());
          final names = {for (final club in data.clubs) club.id: club.name};
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('${header.kind.label} · ${header.state.label}'),
              Text(
                header.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('${groupDate(context, header.startsAt)} · ${header.venue}'),
              if (_error case final error?) ...[
                const SizedBox(height: 8),
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                '동호회 · $accepted팀 확정',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final club in data.clubs) _teamTile(data, club),
              if (data.manager && !cancelled)
                Wrap(
                  spacing: 6,
                  children: [
                    if (forming && occupied < maximum)
                      OutlinedButton(
                        onPressed: _busy ? null : () => _invite(data),
                        child: const Text('동호회 초대'),
                      ),
                    if (forming)
                      FilledButton(
                        onPressed: _busy || pending || accepted < minimum
                            ? null
                            : () => _change(
                                () => widget.api.buildFixtures(widget.id),
                              ),
                        child: const Text('대진 확정'),
                      ),
                    if (!recorded)
                      TextButton(
                        onPressed: _busy ? null : _cancel,
                        child: const Text('대회 취소'),
                      ),
                  ],
                ),
              if (data.manager && forming && (pending || accepted < minimum))
                Text(
                  pending
                      ? '대기 중인 초대에 응답을 받거나 회수해 주세요.'
                      : '대진을 확정하려면 $minimum팀 이상이 필요합니다.',
                ),
              if (data.fixtures.isNotEmpty) ...[
                const Divider(height: 32),
                Text('대진 및 결과', style: Theme.of(context).textTheme.titleMedium),
                for (final fixture in data.fixtures)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${names[fixture.firstClubId]} vs ${names[fixture.secondClubId]}',
                      ),
                      subtitle: Text(
                        '${fixture.round}라운드 · ${fixture.firstScore == null ? '결과 대기' : '${fixture.firstScore} - ${fixture.secondScore}'}',
                      ),
                      trailing: canScore
                          ? TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _score(
                                      fixture,
                                      names[fixture.firstClubId]!,
                                      names[fixture.secondClubId]!,
                                    ),
                              child: Text(
                                fixture.firstScore == null ? '점수 입력' : '수정',
                              ),
                            )
                          : null,
                    ),
                  ),
              ],
              if (data.standings.isNotEmpty &&
                  data.fixtures.isNotEmpty &&
                  !cancelled) ...[
                const Divider(height: 32),
                Text('리그 순위', style: Theme.of(context).textTheme.titleMedium),
                for (final (index, row) in data.standings.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${index + 1}위'),
                    title: Text(row.name),
                    trailing: Text(
                      '${row.wins}승 ${row.losses}패 · 득실 ${row.difference}',
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _CompetitionEditor extends StatefulWidget {
  const _CompetitionEditor({required this.api});
  final GroupCompetitionApi api;

  @override
  State<_CompetitionEditor> createState() => _CompetitionEditorState();
}

class _CompetitionEditorState extends State<_CompetitionEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _venue = TextEditingController();
  late Future<List<Club>> _clubs = _mine();
  CompetitionKind _kind = CompetitionKind.exchange;
  DateTime? _date;
  int? _host;
  bool _busy = false;
  String? _error;

  Future<List<Club>> _mine() async {
    final clubs = await ClubApi(widget.api.transport).mine();
    return clubs
        .where((club) => club.membership == ClubMembership.owner)
        .toList();
  }

  void _reload() {
    final clubs = _mine()..ignore();
    setState(() {
      _clubs = clubs;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    super.dispose();
  }

  Future<void> _datePicker() async {
    final date = await selectGroupDate(context, _date);
    if (mounted && date != null) setState(() => _date = date);
  }

  Future<void> _save(int fallbackHost) async {
    if (_busy || !_form.currentState!.validate()) return;
    final startsAt = _date;
    if (startsAt == null || !startsAt.isAfter(DateTime.now())) {
      setState(() => _error = '미래의 시작 일시를 선택해 주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.create(
        _host ?? fallbackHost,
        _kind,
        _title.text.trim(),
        startsAt,
        _venue.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(result.competition.id);
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('교류전·리그 등록')),
    body: SafeArea(
      child: GroupLoad(
        future: _clubs,
        retry: _reload,
        builder: (clubs) {
          if (clubs.isEmpty) {
            return const GroupEmpty('운영 중인 동호회에서 대회를 주최할 수 있습니다.');
          }
          return Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _host ?? clubs.first.id,
                  decoration: const InputDecoration(labelText: '주최 동호회'),
                  isExpanded: true,
                  items: [
                    for (final club in clubs)
                      DropdownMenuItem(value: club.id, child: Text(club.name)),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _host = value),
                ),
                DropdownButtonFormField<CompetitionKind>(
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: '대회 유형'),
                  items: [
                    for (final kind in CompetitionKind.values)
                      DropdownMenuItem(value: kind, child: Text(kind.label)),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _kind = value!),
                ),
                TextFormField(
                  controller: _title,
                  enabled: !_busy,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: '대회명'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? '대회명을 입력해 주세요.'
                      : null,
                ),
                TextFormField(
                  controller: _venue,
                  enabled: !_busy,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: '장소'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? '장소를 입력해 주세요.'
                      : null,
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _datePicker,
                  icon: const Icon(Icons.event),
                  label: Text(
                    _date == null ? '시작 일시 선택' : groupDate(context, _date!),
                  ),
                ),
                if (_error case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: _busy ? null : () => _save(clubs.first.id),
                  child: const Text('등록'),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _ClubPicker extends StatefulWidget {
  const _ClubPicker({required this.api, required this.excluded});
  final ClubApi api;
  final Set<int> excluded;

  @override
  State<_ClubPicker> createState() => _ClubPickerState();
}

class _ClubPickerState extends State<_ClubPicker> {
  final _search = TextEditingController();
  late Future<List<Club>> _results = widget.api.search();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    final results = widget.api.search(name: _search.text.trim())..ignore();
    setState(() {
      _results = results;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('초대할 동호회 선택')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _search,
            onSubmitted: (_) => _reload(),
            decoration: InputDecoration(
              labelText: '동호회명 또는 체육관명',
              suffixIcon: IconButton(
                onPressed: _reload,
                icon: const Icon(Icons.search),
                tooltip: '검색',
              ),
            ),
          ),
          GroupLoad(
            future: _results,
            retry: _reload,
            builder: (items) {
              final available = items.where(
                (club) => !widget.excluded.contains(club.id),
              );
              return Column(
                children: [
                  if (available.isEmpty)
                    const GroupEmpty('초대할 수 있는 동호회가 없습니다.'),
                  for (final club in available)
                    ListTile(
                      title: Text(club.name),
                      subtitle: Text('${club.region} · ${club.venue}'),
                      trailing: const Icon(Icons.person_add_outlined),
                      onTap: () => Navigator.of(context).pop(club.id),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _ScoreEditor extends StatefulWidget {
  const _ScoreEditor({
    required this.fixture,
    required this.first,
    required this.second,
  });
  final CompetitionFixture fixture;
  final String first, second;

  @override
  State<_ScoreEditor> createState() => _ScoreEditorState();
}

class _ScoreEditorState extends State<_ScoreEditor> {
  final _form = GlobalKey<FormState>();
  late final _first = TextEditingController(
    text: widget.fixture.firstScore?.toString(),
  );
  late final _second = TextEditingController(
    text: widget.fixture.secondScore?.toString(),
  );
  bool _draw = false;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final score = int.tryParse(value?.trim() ?? '');
          return score == null || score < 0 || score > 999
              ? '0~999 사이 점수를 입력해 주세요.'
              : null;
        },
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('대진 결과'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(_first, widget.first),
            _field(_second, widget.second),
            if (_draw) const Text('승패가 결정된 점수를 입력해 주세요.'),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('돌아가기'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          final first = int.parse(_first.text.trim());
          final second = int.parse(_second.text.trim());
          if (first == second) {
            setState(() => _draw = true);
            return;
          }
          Navigator.of(context).pop((first, second));
        },
        child: const Text('저장'),
      ),
    ],
  );
}
