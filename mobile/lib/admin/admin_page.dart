import '../theme/app_text.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'admin_models.dart';
import 'training_editor.dart';
import 'admin_repository.dart';
import 'admin_live_repository.dart';
import '../services/auth_service.dart';

const adminForest = Color(0xff123e2c);
const adminLime = Color(0xffd5f347);
const adminCream = Color(0xfffff9ec);

const _icons = <AdminSection, IconData>{
  AdminSection.dashboard: Icons.dashboard_outlined,
  AdminSection.members: Icons.manage_accounts_outlined,
  AdminSection.activities: Icons.groups_outlined,
  AdminSection.server: Icons.monitor_heart_outlined,
  AdminSection.community: Icons.forum_outlined,
  AdminSection.venues: Icons.location_on_outlined,
  AdminSection.training: Icons.sports_tennis,
};

String _date(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:${date.second.toString().padLeft(2, '0')}';

// 추후 인증된 관리자가 이 화면을 열고 실제 Repository를 주입하도록 연결한다.
class RallyAdminPage extends StatefulWidget {
  const RallyAdminPage({super.key, required this.repository});
  final AdminRepository repository;
  @override
  State<RallyAdminPage> createState() => _RallyAdminPageState();
}

class _RallyAdminPageState extends State<RallyAdminPage> {
  AdminSection _section = AdminSection.dashboard;
  void _open(AdminSection section) => setState(() => _section = section);
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final repo = widget.repository;
    final body = switch (_section) {
      AdminSection.dashboard => _Dashboard(repository: repo, onOpen: _open),
      AdminSection.members => _RecordTabs(
        repository: repo,
        kinds: const [AdminKind.member],
      ),
      AdminSection.activities => _RecordTabs(
        repository: repo,
        kinds: const [
          AdminKind.club,
          AdminKind.recruitment,
          AdminKind.match,
          AdminKind.competition,
        ],
      ),
      AdminSection.server => _ServerPage(repository: repo),
      AdminSection.community => _RecordTabs(
        repository: repo,
        kinds: const [
          AdminKind.post,
          AdminKind.comment,
          AdminKind.report,
          AdminKind.inquiry,
          AdminKind.notice,
          AdminKind.notification,
        ],
      ),
      AdminSection.venues => _RecordTabs(
        repository: repo,
        kinds: const [AdminKind.venue, AdminKind.review],
      ),
      AdminSection.training => _RecordTabs(
        repository: repo,
        kinds: const [AdminKind.tactic, AdminKind.drill],
      ),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(_section.title),
        backgroundColor: adminForest,
        foregroundColor: Colors.white,
        actions: [
          if (!repo.isDemo && Navigator.of(context).canPop())
            IconButton(
              tooltip: '메인으로 돌아가기',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          if (_section != AdminSection.dashboard)
            IconButton(
              tooltip: '대시보드',
              onPressed: () => _open(AdminSection.dashboard),
              icon: const Icon(Icons.home_outlined),
            ),
        ],
      ),
      drawer: wide ? null : Drawer(child: _navigation(close: true)),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 228,
              child: Material(
                color: adminForest,
                child: _navigation(close: false),
              ),
            ),
          Expanded(
            child: Column(
              children: [
                if (repo.isDemo)
                  Container(
                    width: double.infinity,
                    color: adminLime,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    child: const Text(
                      '테스트 모드 · 예시 데이터 / 실제 서버 및 DB 미연동',
                      style: TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.detailSize,
                        fontWeight: AppText.detailWeight,
                      ),
                    ),
                  ),
                Expanded(
                  child: KeyedSubtree(key: ValueKey(_section), child: body),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navigation({required bool close}) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'RALLY ADMIN',
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.titleSize,
              fontWeight: AppText.titleWeight,
              color: close ? adminForest : adminLime,
            ),
          ),
        ),
        for (final section in AdminSection.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: section == _section,
              selectedTileColor: adminLime,
              selectedColor: adminForest,
              textColor: close ? adminForest : Colors.white,
              iconColor: close ? adminForest : Colors.white,
              leading: Icon(_icons[section]),
              title: Text(section.title),
              onTap: () {
                if (close) Navigator.pop(context);
                _open(section);
              },
            ),
          ),
      ],
    ),
  );
}

class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.repository, required this.onOpen});
  final AdminRepository repository;
  final ValueChanged<AdminSection> onOpen;
  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  late Future<Map<String, int?>> _data;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final repo = widget.repository;
    if (repo is LiveAdminRepository) {
      _data = repo.summary();
      return;
    }
    _data = Future.wait(AdminKind.values.map(repo.list)).then((lists) {
      final rows = lists.expand((r) => r);
      int count(AdminKind k, [String? status]) => rows
          .where((r) => r.kind == k && (status == null || r.status == status))
          .length;
      return {
        'members': count(AdminKind.member),
        'clubs': count(AdminKind.club),
        'recruitments': count(AdminKind.recruitment),
        'matches': count(AdminKind.match, 'OPEN'),
        'failed': count(AdminKind.analysis, 'FAILED'),
        'reports': count(AdminKind.report, 'PENDING'),
        'completed': count(AdminKind.analysis, 'COMPLETED'),
      };
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, int?>>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _Failure(snapshot.error, () => setState(_reload));
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final rows = snapshot.data!;
      final stats = [
        ('전체 회원', rows['members']),
        ('등록 클럽', rows['clubs']),
        ('등록 모집', rows['recruitments']),
        ('예정 경기', rows['matches']),
        ('AI 실패', rows['failed']),
        ('미처리 신고', rows['reports']),
      ];
      final done = rows['completed'], failed = rows['failed'];
      return RefreshIndicator(
        onRefresh: () async {
          setState(_reload);
          await _data;
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '운영 현황',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.titleSize,
                      fontWeight: AppText.titleWeight,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '현황 새로고침',
                  onPressed: () => setState(_reload),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            LayoutBuilder(
              builder: (context, c) => GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: c.maxWidth > 650 ? 3 : 2,
                childAspectRatio: 2.1,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                children: [
                  for (final stat in stats)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(stat.$1),
                            Text(
                              '${stat.$2 ?? '—'}',
                              style: const TextStyle(
                                fontFamily: AppText.family,
                                fontSize: AppText.titleSize,
                                fontWeight: AppText.titleWeight,
                                color: adminForest,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI 분석 결과 통계',
                      style: TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.subtitleSize,
                        fontWeight: AppText.subtitleWeight,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (done != null && failed != null)
                      LinearProgressIndicator(
                        value: done + failed == 0 ? 0 : done / (done + failed),
                        color: adminForest,
                        backgroundColor: Colors.red.shade100,
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    const SizedBox(height: 8),
                    Text('완료 ${done ?? '미확인'}건 · 실패 ${failed ?? '미확인'}건'),
                    const Text('— : DB 조회 불가 · 기간별 통계 미연동'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '관리 메뉴',
              style: TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.subtitleSize,
                fontWeight: AppText.subtitleWeight,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, c) => GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: c.maxWidth > 650 ? 3 : 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: c.maxWidth > 650 ? 2.5 : 1.45,
                children: [
                  for (final section in AdminSection.values.where(
                    (s) => s != AdminSection.dashboard,
                  ))
                    Card(
                      child: InkWell(
                        key: ValueKey('admin-${section.name}'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => widget.onOpen(section),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(_icons[section], color: adminForest),
                              const SizedBox(height: 5),
                              Text(
                                section.title,
                                style: const TextStyle(
                                  fontFamily: AppText.family,
                                  fontSize: AppText.itemSize,
                                  fontWeight: AppText.itemWeight,
                                ),
                              ),
                              Text(
                                section.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppText.family,
                                  fontSize: AppText.detailSize,
                                  fontWeight: AppText.detailWeight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _RecordTabs extends StatefulWidget {
  const _RecordTabs({required this.repository, required this.kinds});
  final AdminRepository repository;
  final List<AdminKind> kinds;
  @override
  State<_RecordTabs> createState() => _RecordTabsState();
}

class _RecordTabsState extends State<_RecordTabs> {
  int _index = 0;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (widget.kinds.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              for (var i = 0; i < widget.kinds.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(widget.kinds[i].label),
                    selected: _index == i,
                    onSelected: (_) => setState(() => _index = i),
                  ),
                ),
            ],
          ),
        ),
      Expanded(
        child: _RecordList(
          key: ValueKey(widget.kinds[_index]),
          repository: widget.repository,
          kind: widget.kinds[_index],
        ),
      ),
    ],
  );
}

class _RecordList extends StatefulWidget {
  const _RecordList({super.key, required this.repository, required this.kind});
  final AdminRepository repository;
  final AdminKind kind;
  @override
  State<_RecordList> createState() => _RecordListState();
}

class _RecordListState extends State<_RecordList> {
  late Future<List<AdminRecord>> _data;
  String _query = '', _status = 'ALL';
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _data = widget.repository.list(widget.kind);
  }

  bool get _training =>
      widget.kind == AdminKind.tactic || widget.kind == AdminKind.drill;

  Future<void> _edit(AdminRecord? item) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _training
          ? TrainingEditor(
              repository: widget.repository,
              kind: widget.kind,
              item: item,
            )
          : _EditRecord(
              repository: widget.repository,
              kind: widget.kind,
              item: item,
            ),
    );
    if (mounted && result == true) setState(_reload);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (!widget.repository.isDemo)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            _training
                ? '게시 상태의 목록이 개인 연습 기록과 오늘의 추천에 표시됩니다.'
                : widget.kind.canCreate
                ? '관리용 기록 · 사용자 앱 공개 및 발송 미연동'
                : widget.kind == AdminKind.member
                ? '권한 변경 및 일반 회원 삭제 · 이용 제한 미연동'
                : [AdminKind.report, AdminKind.inquiry].contains(widget.kind)
                ? '접수된 기록 처리 · 사용자 접수 및 응답 전달 미연동'
                : '실제 DB 조회 전용 · 상태 변경 미연동',
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('admin-search'),
                onChanged: (v) => setState(() => _query = v.toLowerCase()),
                decoration: const InputDecoration(
                  hintText: '이름, 제목, 번호 검색',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            IconButton(
              tooltip: '새로고침',
              onPressed: () => setState(_reload),
              icon: const Icon(Icons.refresh),
            ),
            if (widget.kind.canCreate)
              IconButton(
                tooltip: '신규 등록',
                onPressed: () => _edit(null),
                icon: const Icon(Icons.add_circle_outline),
              ),
          ],
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final status in [
              'ALL',
              ...widget.kind.statuses,
              if (!widget.repository.isDemo) 'UNKNOWN',
              if (!widget.repository.isDemo && widget.kind == AdminKind.match)
                'SCHEDULED',
              if (!widget.repository.isDemo && widget.kind == AdminKind.match)
                'COMPLETED',
            ])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text(status == 'ALL' ? '전체' : statusLabel(status)),
                  selected: _status == status,
                  onSelected: (_) => setState(() => _status = status),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<List<AdminRecord>>(
          future: _data,
          builder: (context, s) {
            if (s.hasError) return _Failure(s.error, () => setState(_reload));
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = s.data!
                .where(
                  (r) =>
                      (_status == 'ALL' || r.status == _status) &&
                      '${r.title} ${r.id} ${r.owner} ${r.detail}'
                          .toLowerCase()
                          .contains(_query),
                )
                .toList();
            if (rows.isEmpty) {
              return const Center(child: Text('조회된 데이터가 없습니다.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final r = rows[i];
                return Card(
                  child: ListTile(
                    onTap: () => _edit(r),
                    title: Text(
                      r.title,
                      style: const TextStyle(
                        fontFamily: AppText.family,
                        fontSize: AppText.itemSize,
                        fontWeight: AppText.itemWeight,
                      ),
                    ),
                    subtitle: Text(
                      '${r.id} · ${r.owner.isEmpty ? r.detail : r.owner}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(
                          label: Text(
                            r.kind == AdminKind.member &&
                                    !widget.repository.isDemo
                                ? r.role
                                : statusLabel(r.status),
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}

class _EditRecord extends StatefulWidget {
  const _EditRecord({required this.repository, required this.kind, this.item});
  final AdminRepository repository;
  final AdminKind kind;
  final AdminRecord? item;
  @override
  State<_EditRecord> createState() => _EditRecordState();
}

class _EditRecordState extends State<_EditRecord> {
  late final TextEditingController _title, _detail;
  late String _status, _role;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.item?.title);
    _detail = TextEditingController(text: widget.item?.detail);
    _status = widget.item?.status ?? widget.kind.statuses.first;
    _role = widget.item?.role ?? 'USER';
  }

  @override
  void dispose() {
    _title.dispose();
    _detail.dispose();
    super.dispose();
  }

  bool get _live => !widget.repository.isDemo;
  bool get _editable =>
      !_live ||
      widget.kind.canCreate ||
      [AdminKind.report, AdminKind.inquiry].contains(widget.kind) ||
      (widget.kind == AdminKind.member &&
          widget.item?.id != AuthService.currentId);
  bool get _canDelete =>
      _live &&
      widget.kind == AdminKind.member &&
      widget.item != null &&
      widget.item!.role != 'ADMIN' &&
      widget.item!.id != AuthService.currentId;
  List<String> get _statuses {
    if (widget.item == null) return [widget.kind.statuses.first];
    if (widget.kind == AdminKind.analysis) {
      return [
        widget.item!.status,
        if (widget.item!.status == 'PENDING') 'CANCELLED',
      ];
    }
    if (widget.kind == AdminKind.notification) {
      return widget.kind.statuses
          .where((s) => s != 'SENT' || s == _status)
          .toList();
    }
    return {...widget.kind.statuses, _status}.toList();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('회원 삭제'),
        content: Text('${widget.item!.id} 회원을 실제 DB에서 삭제할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await (widget.repository as LiveAdminRepository).deleteMember(
        widget.item!.id,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool retry = false}) async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = '제목을 입력하세요.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (retry) {
        await widget.repository.retryAnalysis(widget.item!.id);
      } else if (widget.item == null) {
        await widget.repository.create(widget.kind, _title.text, _detail.text);
      } else {
        await widget.repository.save(
          widget.item!.copyWith(
            title: _title.text.trim(),
            detail: _detail.text,
            status: _status,
            role: _role,
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.kind.label} ${widget.item == null ? '등록' : '상세'}'),
    content: SingleChildScrollView(
      child: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.item != null)
              Text('${widget.item!.id} · ${widget.item!.owner}'),
            if (widget.item?.originalDetail.isNotEmpty == true)
              Text('접수 본문: ${widget.item!.originalDetail}'),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              readOnly: !widget.kind.canCreate,
              decoration: const InputDecoration(labelText: '이름 / 제목'),
            ),
            TextField(
              controller: _detail,
              readOnly:
                  !(widget.kind.canCreate ||
                      widget.kind == AdminKind.inquiry ||
                      widget.kind == AdminKind.report),
              maxLines: 3,
              decoration: const InputDecoration(labelText: '세부 내용 / 처리 메모'),
            ),
            if (widget.item != null &&
                (!_live || (_editable && widget.kind != AdminKind.member)))
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: '상태'),
                items: _statuses
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(statusLabel(s)),
                      ),
                    )
                    .toList(),
                onChanged: _busy ? null : (s) => setState(() => _status = s!),
              ),
            if (_live &&
                widget.item != null &&
                (!_editable || widget.kind == AdminKind.member))
              Text('상태: ${statusLabel(_status)}'),
            if (widget.kind == AdminKind.member)
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: '권한'),
                items: const [
                  DropdownMenuItem(value: 'USER', child: Text('일반 회원')),
                  DropdownMenuItem(value: 'ADMIN', child: Text('관리자')),
                ],
                onChanged: _busy || !_editable
                    ? null
                    : (v) => setState(() => _role = v!),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('닫기'),
      ),
      if (!_live &&
          widget.kind == AdminKind.analysis &&
          widget.item?.status == 'FAILED')
        TextButton(
          onPressed: _busy ? null : () => _save(retry: true),
          child: const Text('재시도'),
        ),
      if (_canDelete)
        TextButton(
          onPressed: _busy ? null : _delete,
          child: const Text('회원 삭제'),
        ),
      if (_editable)
        FilledButton(
          onPressed: _busy ? null : () => _save(),
          child: Text(_busy ? '처리 중' : '저장'),
        ),
    ],
  );
}

class _ServerPage extends StatefulWidget {
  const _ServerPage({required this.repository});
  final AdminRepository repository;
  @override
  State<_ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<_ServerPage> {
  int _tab = 0;
  late Future<MonitorSnapshot> _snapshot;
  Timer? _timer;
  bool _auto = false;
  @override
  void initState() {
    super.initState();
    _snapshot = widget.repository.monitor();
  }

  void _refresh() => setState(() => _snapshot = widget.repository.monitor());
  void _toggle(bool value) {
    setState(() => _auto = value);
    _timer?.cancel();
    if (value) {
      _timer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (mounted && _tab < 2) _refresh();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            for (final (i, label) in [
              '성능',
              '상태',
              'AI 작업',
              '오류 로그',
              '활동 로그',
            ].indexed)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _tab == i,
                  onSelected: (_) => setState(() => _tab = i),
                ),
              ),
          ],
        ),
      ),
      if (_tab < 2)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const Expanded(child: Text('10초 자동 갱신')),
              Switch(value: _auto, onChanged: _toggle),
              IconButton(
                onPressed: _refresh,
                tooltip: '모니터링 새로고침',
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
      Expanded(
        child: _tab == 2
            ? _RecordList(
                repository: widget.repository,
                kind: AdminKind.analysis,
              )
            : _tab >= 3
            ? _LogList(
                key: ValueKey(_tab),
                repository: widget.repository,
                audit: _tab == 4,
              )
            : FutureBuilder<MonitorSnapshot>(
                future: _snapshot,
                builder: (context, s) {
                  if (s.hasError) return _Failure(s.error, _refresh);
                  if (!s.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final data = s.data!;
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        '최근 확인: ${_date(data.checkedAt)}',
                        style: const TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.detailSize,
                          fontWeight: AppText.detailWeight,
                        ),
                      ),
                      if (_tab == 0)
                        for (final m in data.metrics)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          m.name,
                                          style: const TextStyle(
                                            fontFamily: AppText.family,
                                            fontSize: AppText.itemSize,
                                            fontWeight: AppText.itemWeight,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        m.value == null
                                            ? '미수집'
                                            : '${m.value!.toStringAsFixed(0)}${m.unit}',
                                        style: const TextStyle(
                                          fontFamily: AppText.family,
                                          fontSize: AppText.subtitleSize,
                                          fontWeight: AppText.subtitleWeight,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (m.max != null && m.value != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 12),
                                      child: LinearProgressIndicator(
                                        value: (m.value! / m.max!)
                                            .clamp(0.0, 1.0)
                                            .toDouble(),
                                        minHeight: 8,
                                        color: m.value! >= 80
                                            ? Colors.orange
                                            : adminForest,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      if (_tab == 1)
                        for (final h in data.health)
                          Card(
                            child: ListTile(
                              leading: Icon(
                                Icons.circle,
                                color: switch (h.status) {
                                  'UP' => Colors.green,
                                  'DOWN' => Colors.red,
                                  'DEGRADED' => Colors.orange,
                                  _ => Colors.grey,
                                },
                                size: 15,
                              ),
                              title: Text(h.name),
                              subtitle: Text(h.message),
                              trailing: Text(switch (h.status) {
                                'UP' => '정상',
                                'DOWN' => '오류',
                                'DEGRADED' => '주의',
                                _ => '미확인',
                              }),
                              onTap:
                                  h.status == 'DOWN' || h.status == 'DEGRADED'
                                  ? () => setState(() => _tab = 3)
                                  : null,
                            ),
                          ),
                    ],
                  );
                },
              ),
      ),
    ],
  );
}

class _LogList extends StatefulWidget {
  const _LogList({super.key, required this.repository, required this.audit});
  final AdminRepository repository;
  final bool audit;
  @override
  State<_LogList> createState() => _LogListState();
}

class _LogListState extends State<_LogList> {
  late Future<List<AdminLog>> _data;
  String _query = '', _level = 'ALL';
  bool _unresolved = false;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _data = widget.repository.logs(audit: widget.audit);
  }

  Future<void> _detail(AdminLog log) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(log.type),
        content: SingleChildScrollView(
          child: Text(
            '${_date(log.time)}\n${log.source} · ${log.level}\n\n${log.message}\n\n${log.detail}\n요청 ID: ${log.requestId}\n${log.resolved ? "처리 완료" : "미처리"}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('닫기'),
          ),
          if (!widget.audit && !log.resolved)
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('오류 확인 처리'),
            ),
        ],
      ),
    );
    if (result == true) {
      try {
        await widget.repository.resolveLog(log);
        if (mounted) setState(_reload);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(e.toString())));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _query = v.toLowerCase()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '오류 유형 / 서버 / 요청 ID',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            IconButton(
              onPressed: () => setState(_reload),
              tooltip: '로그 새로고침',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
      if (!widget.audit)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final l in ['ALL', 'INFO', 'WARN', 'ERROR', 'CRITICAL'])
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: ChoiceChip(
                    label: Text(l == 'ALL' ? '전체' : l),
                    selected: _level == l,
                    onSelected: (_) => setState(() => _level = l),
                  ),
                ),
              FilterChip(
                label: const Text('미처리만'),
                selected: _unresolved,
                onSelected: (v) => setState(() => _unresolved = v),
              ),
            ],
          ),
        ),
      Expanded(
        child: FutureBuilder<List<AdminLog>>(
          future: _data,
          builder: (context, s) {
            if (s.hasError) return _Failure(s.error, () => setState(_reload));
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final rows = s.data!
                .where(
                  (l) =>
                      (_level == 'ALL' || _level == l.level) &&
                      (!_unresolved || !l.resolved) &&
                      '${l.source} ${l.type} ${l.message} ${l.requestId}'
                          .toLowerCase()
                          .contains(_query),
                )
                .toList();
            if (rows.isEmpty) return const Center(child: Text('표시할 로그가 없습니다.'));
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final l = rows[i];
                return Card(
                  child: ListTile(
                    onTap: () => _detail(l),
                    leading: Icon(
                      l.level == 'ERROR'
                          ? Icons.error_outline
                          : Icons.info_outline,
                      color: l.level == 'ERROR' ? Colors.red : adminForest,
                    ),
                    title: Text(l.type),
                    subtitle: Text(
                      '${l.source} · ${_date(l.time)}\n${l.message}',
                    ),
                    isThreeLine: true,
                    trailing: !widget.audit
                        ? Text(l.resolved ? '완료' : '미처리')
                        : null,
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}

class _Failure extends StatelessWidget {
  const _Failure(this.error, this.retry);
  final Object? error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('데이터를 불러오지 못했습니다.'),
        if (error is StateError)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(error.toString(), textAlign: TextAlign.center),
          ),
        TextButton(onPressed: retry, child: const Text('다시 시도')),
      ],
    ),
  );
}
