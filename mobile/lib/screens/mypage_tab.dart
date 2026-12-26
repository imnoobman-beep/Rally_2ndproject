import '../theme/app_text.dart';

import 'dart:async';
import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:flutter/gestures.dart' show kPrimaryButton, kTouchSlop;
import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../services/auth_service.dart';
import '../design/rally_theme.dart';
import '../services/guest_group_api.dart';
import '../services/recruitment_api.dart';
import 'activity_history_screen.dart';
import 'club_directory.dart';
import 'group_my_activity.dart';
import '../services/group_client.dart';
import '../services/member_level_api.dart';
import '../widgets/guest_history.dart';
import '../services/mypage_member_api.dart';
import '../services/mypage_store.dart';
import '../services/rally_calendar.dart';
import '../widgets/glass_popup.dart';
import '../widgets/home_calendar.dart';
import '../widgets/score_photo_input.dart';
import '../widgets/rally_date_calendar.dart';
import '../widgets/web_growth_card.dart';
import 'match_self_review_screen.dart';

const _forest = Color(0xff123e2c);
const _lime = Color(0xffd5f347);
const _cream = Color(0xfffff9ec);
const _grades = ['왕초심', '초심', 'D', 'C', 'B', 'A', '준자강', '자강'];

// 프로필의 지역/전국 선택 항목은 여기서 각각 바꿉니다. 대회 출전 급수는 _grades를 사용합니다.
const _localProfileGrades = [..._grades];
const _unsetGrade = '미설정';
const _nationalProfileGrades = [_unsetGrade, ..._grades];
const _sports = ['단식', '복식', '혼합복식'];
const _divisions = ['전국대회', '구대회'];
const _ages = ['20대', '30대', '40대', '50대', '60대', '기타'];
const _rounds = ['예선 탈락', '16강', '8강', '4강(준결승)', '결승', '준우승', '우승'];
const _drills = ['풋워크', '스매시', '서브', '드롭', '클리어', '수비', '복식 로테이션', '기타'];
const _noticeDays = 3;

// flutter run -d chrome -t lib/screens/mypage_tab.dart
void main() {
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RallyDesign.theme(),
      home: Scaffold(
        appBar: AppBar(title: const Text('마이페이지')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: const SingleChildScrollView(
              padding: EdgeInsets.all(18),
              child: MyPageTab(),
            ),
          ),
        ),
      ),
    ),
  );
}

typedef _Record = Map<String, dynamic>;

String _dateText(DateTime date) => date.toIso8601String().substring(0, 10);
String _text(_Record record, String key, [String fallback = '']) =>
    record[key]?.toString() ?? fallback;
int _number(_Record record, String key) => (record[key] as int?) ?? 0;

// 이전 프로필에서 'grade'에 저장한 급수는 지역 급수로 읽습니다.
String _localProfileGrade(_Record profile) =>
    _text(profile, 'localGrade', _text(profile, 'grade')).trim();

Future<void> openTournamentRecords(
  BuildContext context,
  RallyCalendar calendar,
) async {
  Box<dynamic> box;
  try {
    box = await openMyPageStore(calendar.practiceMemberId);
  } catch (_) {
    if (context.mounted) _message(context, '대회 기록을 불러오지 못했습니다.');
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    glassPopupRoute(
      context,
      force: true,
      builder: (_) =>
          _RecordsPage(box: box, kind: _RecordKind.event, calendar: calendar),
    ),
  );
}

class MyPageTab extends StatefulWidget {
  const MyPageTab({super.key, this.calendar, this.guest = false});
  final bool guest;
  final RallyCalendar? calendar;

  @override
  State<MyPageTab> createState() => _MyPageTabState();
}

class _MyPageTabState extends State<MyPageTab> with WidgetsBindingObserver {
  Box<dynamic>? _box;
  Object? _loadError;
  // 회원 테이블에 저장된 급수·구력. 아직 읽지 못했으면 null입니다.
  MemberLevel? _level;
  Timer? _timer;
  String? _storeMemberId;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  Future<void> _load() async {
    final memberId = AuthService.currentId;
    final version = ++_loadVersion;
    _storeMemberId = memberId;
    try {
      final box = await openMyPageStore(
        widget.calendar?.practiceMemberId ?? memberId,
      );
      if (mounted &&
          version == _loadVersion &&
          memberId == AuthService.currentId) {
        setState(() {
          _box = box;
          _loadError = null;
        });
        await _loadLevel(memberId);
      }
    } catch (error) {
      if (mounted && version == _loadVersion) {
        setState(() => _loadError = error);
      }
    }
  }

  Future<void> _loadLevel(String memberId) async {
    if (memberId.isEmpty) return;
    try {
      final level = await const MemberLevelApi().view();
      if (mounted && memberId == AuthService.currentId) {
        setState(() => _level = level);
      }
    } on GroupRequestException {
      // 서버에 연결하지 못하면 이 기기에 저장된 급수를 보여 줍니다.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  _Record get _profile {
    final local = Map<String, dynamic>.from(
      _box!.get('profile', defaultValue: <String, dynamic>{}) as Map,
    );
    final user = AuthService.currentUser;
    if (user == null || AuthService.currentId.isEmpty) return local;
    final level = _level;
    return {
      ...local,
      ...MyPageMemberApi.profileFromUser(user),
      if (level != null && !level.isEmpty) ...level.toProfile(),
    };
  }

  List<_Record> _records(String key) {
    final rows = _box!.get(key, defaultValue: <dynamic>[]) as List;
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  List<_Record> _due() {
    final now = DateUtils.dateOnly(DateTime.now());
    final latest = DateTime(now.year, now.month, now.day + _noticeDays);
    final result = _records('plans').where((plan) {
      final date = DateTime.tryParse(_text(plan, 'date'));
      return plan['done'] != true &&
          date != null &&
          !date.isBefore(now) &&
          !date.isAfter(latest);
    }).toList();
    result.sort((a, b) => _text(a, 'date').compareTo(_text(b, 'date')));
    return result;
  }

  Future<void> _show(Widget page) async {
    await Navigator.of(
      context,
    ).push<void>(glassPopupRoute(context, force: true, builder: (_) => page));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_storeMemberId != AuthService.currentId) {
      _box = null;
      _level = null;
      _loadError = null;
      _storeMemberId = AuthService.currentId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final box = _box;
    if (box == null) {
      return _loadError == null
          ? const Center(child: CircularProgressIndicator())
          : OutlinedButton(
              onPressed: _load,
              child: const Text('기록을 열 수 없습니다. 다시 시도'),
            );
    }

    final profile = _profile;
    final events = _records('events');
    final practice = _records('practice');
    final wins = events.fold(0, (sum, row) => sum + _number(row, 'wins'));
    final losses = events.fold(0, (sum, row) => sum + _number(row, 'losses'));
    final due = _due();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProfileFlipCard(
          profile: profile,
          nickname: _text(profile, 'nickname').isNotEmpty
              ? _text(profile, 'nickname')
              : _text(profile, 'name').isNotEmpty
              ? _text(profile, 'name')
              : '랠리 플레이어',
          intro: _text(profile, 'intro'),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: RallyDesign.green),
            onPressed: () => _show(
              _ProfilePage(
                box: box,
                profile: profile,
                memberId: AuthService.currentId,
                level: _level,
                onLevelSaved: (level) => _level = level,
              ),
            ),
            child: const Text('프로필 관리'),
          ),
        ),
        Card(
          color: RallyDesign.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Row(
              children: [
                _stat(_rate(wins, wins + losses), '대회 승률'),
                _stat('${events.length}회', '참가 대회'),
                _stat('${practice.length}회', '연습 기록'),
              ],
            ),
          ),
        ),
        if (due.isNotEmpty)
          Card(
            color: RallyDesign.raised,
            child: ListTile(
              leading: const Icon(
                Icons.notifications_active_outlined,
                color: RallyDesign.green,
              ),
              title: Text('3일 이내 일정 ${due.length}건'),
              subtitle: Text(
                '${_text(due.first, 'date')} · ${_text(due.first, 'title')}',
              ),
              onTap: () => _show(
                _RecordsPage(
                  box: box,
                  kind: _RecordKind.plan,
                  initialDate: DateTime.tryParse(_text(due.first, 'date')),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        _MyPageMenuGrid(
          tiles: [
            if (kIsWeb || io.Platform.isAndroid)
              _MyPageMenuTile(
                icon: Icons.sports_tennis,
                title: '내 영상 기록',
                subtitle: '영상별 성장 분석',
                onTap: () => _show(
                  Builder(
                    builder: (context) => glassPopupPage(
                      context,
                      appBar: AppBar(title: const Text('내 영상 기록')),
                      body: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (kIsWeb)
                            WebGrowthCard(
                              key: ValueKey(AuthService.currentId),
                              signedIn: AuthService.isLoggedIn,
                            )
                          else
                            GuestHistory(
                              key: ValueKey(AuthService.currentId),
                              mineOnly: true,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            _MyPageMenuTile(
              icon: Icons.groups_outlined,
              title: '모임',
              subtitle: '내 모임 활동과 일정',

              onTap: () => _show(
                GroupMyActivity(
                  api: widget.guest
                      ? const GuestGroupApi()
                      : const RecruitmentApi(),
                  calendar: widget.calendar,
                ),
              ),
            ),
            _MyPageMenuTile(
              icon: Icons.person_outline,
              title: '동호회',
              subtitle: '내가 개설하거나 가입한 동호회',

              onTap: () => _show(
                Builder(
                  builder: (context) => glassPopupPage(
                    context,
                    appBar: AppBar(title: const Text('MY 동호회')),
                    body: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: [
                        ClubDirectory(
                          recruitmentApi: widget.guest
                              ? const GuestGroupApi()
                              : const RecruitmentApi(),
                          mine: true,
                          calendar: widget.calendar,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (!widget.guest)
              _MyPageMenuTile(
                icon: Icons.history,
                title: '활동 이력',
                subtitle: '모임·출석·매칭·경기·영상 분석 기록',

                onTap: () => _show(
                  ActivityHistoryScreen(memberId: AuthService.currentId),
                ),
              ),
            for (final kind in _RecordKind.values)
              _MyPageMenuTile(
                icon: kind.icon,
                title: kind.title,

                onTap: () => _show(
                  _RecordsPage(box: box, kind: kind, calendar: widget.calendar),
                ),
              ),
            _MyPageMenuTile(
              icon: Icons.rate_review_outlined,
              title: '경기 후 자기 리뷰',
              subtitle: '끝난 단식·복식 경기마다 나만의 리뷰',

              onTap: () =>
                  _show(MatchSelfReviewScreen(memberId: AuthService.currentId)),
            ),
            _MyPageMenuTile(
              icon: Icons.photo_library_outlined,
              title: '내 사진과 영상',

              onTap: () => _show(_GalleryPage(box: box)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stat(String value, String label) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.subtitleSize,
            fontWeight: AppText.subtitleWeight,
          ),
        ),
        Text(label),
      ],
    ),
  );
}

class _MyPageMenuGrid extends StatelessWidget {
  const _MyPageMenuGrid({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      const spacing = 12.0;
      if (constraints.maxWidth < 290 * scale) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: spacing,
          children: tiles,
        );
      }
      return Column(
        spacing: spacing,
        children: [
          for (var index = 0; index < tiles.length; index += 2)
            IntrinsicHeight(
              child: Row(
                spacing: spacing,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tiles[index]),
                  Expanded(
                    child: index + 1 < tiles.length
                        ? tiles[index + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _MyPageMenuTile extends StatelessWidget {
  const _MyPageMenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(18));
    final type = Theme.of(context).textTheme;
    return Material(
      elevation: 3,
      shadowColor: const Color(0x47213c2e),
      color: RallyDesign.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: RallyDesign.stroke),
          gradient: RallyDesign.glassGradient,
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 108),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: RallyDesign.raised,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(icon, size: 21, color: RallyDesign.green),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    title,
                    style: type.titleSmall?.copyWith(
                      fontFamily: AppText.family,
                      fontSize: AppText.itemSize,
                      fontWeight: AppText.itemWeight,
                      color: RallyDesign.text,
                    ),
                  ),
                  if (subtitle case final label?) ...[
                    const SizedBox(height: 3),
                    Text(
                      label,
                      style: type.bodySmall?.copyWith(color: RallyDesign.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _rate(int successes, int total) =>
    total == 0 ? '—' : '${(successes * 100 / total).round()}%';

enum _RecordKind {
  event('events', '대회 참가 기록', Icons.emoji_events_outlined),
  practice('practice', '개인 연습 기록', Icons.edit_note),
  plan('plans', '목표 연습과 참가 예정', Icons.event_available_outlined);

  const _RecordKind(this.key, this.title, this.icon);
  final String key;
  final String title;
  final IconData icon;
}

class _ProfilePage extends StatelessWidget {
  const _ProfilePage({
    required this.box,
    required this.profile,
    required this.memberId,
    required this.level,
    required this.onLevelSaved,
  });
  final Box<dynamic> box;
  final _Record profile;
  final String memberId;
  final MemberLevel? level;
  final ValueChanged<MemberLevel> onLevelSaved;

  Future<String?> _askPassword(BuildContext context) {
    var password = '';
    return showGlassPopupDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('회원정보 변경 확인'),
        content: TextField(
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: '현재 비밀번호'),
          onChanged: (value) => password = value,
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(password),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial = {
      ...profile,
      'localGrade': _localProfileGrade(profile),
      'nationalGrade': _text(profile, 'nationalGrade', _unsetGrade),
      'playingSince': _text(profile, 'playingSince', _unsetGrade),
    };
    return _EntryForm(
      title: '프로필 관리',
      initial: initial,
      editAvatar: true,
      // 프로필 관리에 들어오면 사진과 기본 정보보다 먼저 급수 선택을 표시합니다.
      leadingFields: [
        const _Field(
          'localGrade',
          '지역 급수 (구)',
          options: _localProfileGrades,
          requiredValue: false,
        ),
        const _Field(
          'nationalGrade',
          '전국 급수',
          options: _nationalProfileGrades,
          requiredValue: false, // 전국 급수가 없으면 '미설정'을 선택할 수 있습니다.
        ),
        // 해가 바뀌어도 구력이 맞도록 기간 대신 시작 연도를 저장합니다.
        _Field(
          'playingSince',
          '배드민턴 시작 연도 (모임에 구력으로 표시)',
          options: [
            _unsetGrade,
            for (var year = DateTime.now().year; year >= 1950; year--) '$year',
          ],
          requiredValue: false,
        ),
      ],
      fields: const [
        _Field('name', '이름', limit: 50, requiredValue: false),
        _Field('nickname', '닉네임', limit: 50, requiredValue: false),
        _Field(
          'email',
          '이메일',
          limit: 100,
          requiredValue: false,
          keyboard: TextInputType.emailAddress,
        ),
        _Field('address', '주소', limit: 255, requiredValue: false),
        _Field('interests', '관심 분야', limit: 255, requiredValue: false),
        _Field(
          'contact',
          '연락처',
          requiredValue: false,
          keyboard: TextInputType.phone,
          limit: 25,
        ),
        _Field(
          'gender',
          '성별',
          options: ['여성', '남성', '기타', '선택 안 함'],
          requiredValue: false,
        ),
        _Field(
          'birthday',
          '생년월일',
          date: true,
          birthday: true,
          requiredValue: false,
        ),
        _Field('intro', '한 줄 소개', limit: 2000, lines: 3, requiredValue: false),
      ],
      save: (values) async {
        if (AuthService.currentId != memberId) {
          throw const MyPageProfileException('회원이 변경되었습니다. 마이페이지를 다시 열어 주세요.');
        }
        if (memberId.isNotEmpty &&
            MyPageMemberApi.hasChanges(profile, values)) {
          if ((AuthService.currentUser?['provider'] ?? '')
                  .toString()
                  .toUpperCase() !=
              'LOCAL') {
            throw const MyPageProfileException(
              '소셜 회원의 DB 정보 변경은 아직 지원하지 않습니다.',
            );
          }
          final password = await _askPassword(context);
          if (password == null) throw const MyPageProfileCancelled();
          await MyPageMemberApi.save(memberId, password, values, profile);
        }
        final nextLevel = MemberLevel.fromProfile(values);
        if (memberId.isNotEmpty &&
            AuthService.currentId == memberId &&
            !nextLevel.sameAs(level ?? MemberLevel.fromProfile(initial))) {
          try {
            onLevelSaved(await const MemberLevelApi().save(nextLevel));
          } on GroupRequestException catch (error) {
            throw MyPageProfileException('급수·구력을 저장하지 못했습니다. ${error.message}');
          }
        }
        if (AuthService.currentId != memberId) {
          throw const MyPageProfileException('회원이 변경되었습니다. 마이페이지를 다시 열어 주세요.');
        }
        // DB 기본 정보는 Hive에 중복 저장하지 않습니다.
        await box.put('profile', {
          for (final entry in values.entries)
            if (memberId.isEmpty ||
                !MyPageMemberApi.profileKeys.contains(entry.key))
              entry.key: entry.value,
          'grade': values['localGrade'],
        });
      },
    );
  }
}

class _RecordsPage extends StatefulWidget {
  const _RecordsPage({
    required this.box,
    required this.kind,
    this.initialDate,
    this.calendar,
  });
  final RallyCalendar? calendar;
  final Box<dynamic> box;
  final _RecordKind kind;
  final DateTime? initialDate;

  @override
  State<_RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<_RecordsPage> {
  static const _eventFields = [
    _Field('title', '참가 대회 명칭', limit: 60),
    _Field('date', '참가 날짜', date: true),
    _Field('sport', '참가 종목', options: _sports),
    _Field('partner', '복식 파트너', requiredValue: false, limit: 30),
    _Field('division', '출전 구분', options: _divisions),
    _Field('age', '출전 연령부', options: _ages),
    _Field('grade', '출전 급수', options: _grades),
    _Field('round', '최종 결과', options: _rounds),
    _Field('wins', '경기 승수', integer: true),
    _Field('losses', '경기 패수', integer: true),
    _Field(
      'memo',
      '대회 내용 · 상대, 경기 흐름, 소감',
      requiredValue: false,
      lines: 3,
      limit: 300,
    ),
  ];
  static const _practiceFields = [
    _Field('title', '연습 제목', requiredValue: false, limit: 60),
    _Field('date', '연습 날짜', date: true),
    _Field('drill', '연습 종류', options: _drills),
    _Field('minutes', '연습 시간(분)', integer: true, minimum: 1),
    _Field('attempts', '총 횟수', integer: true, minimum: 1),
    _Field('successes', '성공 횟수', integer: true),
    _Field('memo', '피드백', requiredValue: false, lines: 3, limit: 300),
  ];
  static const _planFields = [
    _Field('planType', '기록 종류', options: ['목표 연습', '운동 참가 예정']),
    _Field('title', '일정 이름', limit: 60),
    _Field('date', '예정 날짜', date: true),
    _Field('memo', '목표 또는 장소', requiredValue: false, lines: 3, limit: 300),
  ];

  String _filter = '전체';
  late DateTime _selectedDay;
  RallyCalendarView _calendarView = RallyCalendarView.month;
  bool _changingPlan = false;
  RallyCalendar? _practiceCalendar;
  Future<void>? _calendarLoad;

  Future<void> _loadRecordCalendar() async {
    await Future.wait<void>([
      _practiceCalendar!.load(),
      if (widget.kind == _RecordKind.practice)
        _practiceCalendar!.loadAttendance(),
    ]);
  }

  @override
  void dispose() {
    if (widget.calendar == null) _practiceCalendar?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _selectedDay = DateUtils.dateOnly(widget.initialDate ?? DateTime.now());
    if (widget.initialDate != null) _calendarView = RallyCalendarView.day;
    if (widget.kind != _RecordKind.plan) {
      final memberId = AuthService.currentId;
      _practiceCalendar =
          widget.calendar ??
          RallyCalendar(guest: memberId.isEmpty, memberId: memberId);
      _calendarLoad = _loadRecordCalendar();
    }
  }

  List<_Record> get _items {
    final rows =
        widget.box.get(widget.kind.key, defaultValue: <dynamic>[]) as List;
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<void> _edit([_Record? row]) async {
    final kind = widget.kind;
    DateTime? savedDate;
    final initial =
        row ??
        <String, dynamic>{
          'date': _dateText(_selectedDay),
          if (kind == _RecordKind.event) ...{'wins': 0, 'losses': 0},
          if (kind == _RecordKind.practice) 'successes': 0,
        };
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        force: true,
        builder: (_) => _EntryForm(
          title: row == null ? '${kind.title} 추가' : '${kind.title} 수정',
          initial: initial,
          editScores: kind == _RecordKind.event,
          fields: switch (kind) {
            _RecordKind.event => _eventFields,
            _RecordKind.practice => _practiceFields,
            _RecordKind.plan => _planFields,
          },
          save: (values) async {
            if (kind == _RecordKind.event && values['sport'] == '단식') {
              values.remove('partner');
            }
            final items = _items;
            if (row == null) {
              values['id'] = DateTime.now().microsecondsSinceEpoch;
              items.add(values);
            } else {
              final index = _recordIndex(items, row);
              if (index < 0) throw StateError('기록을 찾을 수 없습니다.');
              items[index] = {...row, ...values};
              if (kind == _RecordKind.event && values['sport'] == '단식') {
                items[index].remove('partner');
              }
            }
            await widget.box.put(kind.key, items);
            savedDate = DateTime.tryParse(_text(values, 'date'));
          },
        ),
      ),
    );
    if (mounted) {
      setState(() {
        final date = savedDate;
        if (date != null) {
          _selectedDay = date;
        }
      });
    }
  }

  int _recordIndex(List<_Record> items, _Record row) {
    final id = row['id'];
    return items.indexWhere(
      (item) => id == null ? mapEquals(item, row) : item['id'] == id,
    );
  }

  Future<void> _changePlan(_Record row, {bool delete = false}) async {
    if (_changingPlan) return;
    setState(() => _changingPlan = true);
    try {
      if (delete) {
        final confirmed = await showGlassPopupDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('일정 삭제'),
            content: Text('“${_text(row, 'title')}” 일정을 삭제할까요?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('취소'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('삭제'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      final items = _items;
      final index = _recordIndex(items, row);
      if (index < 0) {
        _message(context, '일정을 찾을 수 없습니다.');
        return;
      }
      if (delete) {
        items.removeAt(index);
      } else {
        items[index]['done'] = items[index]['done'] != true;
      }
      await widget.box.put(widget.kind.key, items);
      if (mounted && delete) _message(context, '일정을 삭제했습니다.');
    } catch (_) {
      if (mounted) {
        _message(context, delete ? '일정을 삭제하지 못했습니다.' : '일정을 저장하지 못했습니다.');
      }
    } finally {
      if (mounted) setState(() => _changingPlan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final calendar = _practiceCalendar;
    if (calendar == null) return _buildRecords(context);
    return FutureBuilder<void>(
      future: _calendarLoad,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: calendar,
        builder: (context, _) =>
            _buildRecords(context, calendarError: snapshot.hasError),
      ),
    );
  }

  Widget _buildRecords(BuildContext context, {bool calendarError = false}) {
    final kind = widget.kind;
    final items = _items;
    final startText = _dateText(_calendarView.start(_selectedDay));
    final endText = _dateText(_calendarView.end(_selectedDay));
    bool inPeriod(String day) =>
        day.compareTo(startText) >= 0 && day.compareTo(endText) < 0;
    final attendance = kind == _RecordKind.practice
        ? _practiceCalendar?.attendance ?? const <String>{}
        : const <String>{};
    final linkedEntries = <String, List<CalendarEntry>>{};
    for (final entry in _practiceCalendar?.entries ?? const <CalendarEntry>[]) {
      if (kind == _RecordKind.practice && entry.kind == CalendarKind.memo ||
          kind == _RecordKind.event &&
              (entry.kind == CalendarKind.hosted ||
                  entry.kind == CalendarKind.joined)) {
        (linkedEntries[calendarDayKey(entry.day)] ??= []).add(entry);
      }
    }
    final linkedDays = {
      ...attendance,
      ...linkedEntries.keys,
    }.where(inPeriod).toList()..sort((a, b) => b.compareTo(a));
    final recordCounts = <String, int>{
      for (final entry in linkedEntries.entries) entry.key: entry.value.length,
    };
    for (final row in items) {
      if (kind == _RecordKind.event &&
          _filter != '전체' &&
          row['division'] != _filter) {
        continue;
      }
      final date = _text(row, 'date');
      recordCounts.update(date, (count) => count + 1, ifAbsent: () => 1);
    }
    final visible =
        items
            .where(
              (row) =>
                  inPeriod(_text(row, 'date')) &&
                  (kind != _RecordKind.event ||
                      _filter == '전체' ||
                      row['division'] == _filter),
            )
            .toList()
          ..sort(
            (a, b) => kind == _RecordKind.plan
                ? _text(a, 'date').compareTo(_text(b, 'date'))
                : _text(b, 'date').compareTo(_text(a, 'date')),
          );
    final wins = visible.fold(0, (value, row) => value + _number(row, 'wins'));
    final losses = visible.fold(
      0,
      (value, row) => value + _number(row, 'losses'),
    );

    return glassPopupPage(
      context,
      appBar: AppBar(title: Text(kind.title)),
      body: ListView(
        shrinkWrap: isInGlassPopup(context),
        padding: const EdgeInsets.all(16),
        children: [
          if (kind == _RecordKind.event) ...[
            Card(
              color: RallyDesign.raised,
              child: ListTile(
                title: Text('경기 승률 ${_rate(wins, wins + losses)}'),
                subtitle: Text('$wins승 $losses패 · 대회 ${visible.length}회'),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final label in ['전체', ..._divisions])
                  ChoiceChip(
                    label: Text(label),
                    selected: _filter == label,
                    showCheckmark: false,
                    selectedColor: RallyDesign.lime,
                    labelStyle: TextStyle(
                      color: _filter == label
                          ? RallyDesign.ink
                          : RallyDesign.text,
                    ),
                    onSelected: (_) => setState(() => _filter = label),
                  ),
              ],
            ),
          ],
          ...[
            RallyDateCalendar(
              view: _calendarView,
              selectedDay: _selectedDay,
              counts: recordCounts,
              attendance: attendance,
              onNavigate: (day) => setState(() => _selectedDay = day),
              onViewSelected: (view) => setState(() => _calendarView = view),
              onDaySelected: (date) => setState(() {
                _selectedDay = date;
                _calendarView = RallyCalendarView.day;
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
              child: Text(
                '${_calendarView.label} 기록 · ${visible.length}건',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
          if (calendarError)
            TextButton(
              onPressed: () =>
                  setState(() => _calendarLoad = _loadRecordCalendar()),
              child: const Text('연동 달력을 읽지 못했어요. 다시 시도'),
            ),
          if (visible.isEmpty && linkedDays.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                kind == _RecordKind.event
                    ? '표시할 기록이 없습니다.'
                    : '선택한 기간에 기록이 없습니다.',
              ),
            ),
          for (final row in visible) _recordCard(row),
          if (linkedDays.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
              child: Text(
                kind == _RecordKind.event ? '경기 탭에서 추가한 일정' : '홈 달력 출석·메모',
                style: const TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.subtitleSize,
                  fontWeight: AppText.subtitleWeight,
                ),
              ),
            ),
            for (final day in linkedDays)
              Card(
                color: RallyDesign.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      title: Text(day),
                      trailing: attendance.contains(day)
                          ? const Text('출석 완료')
                          : null,
                    ),
                    for (final entry
                        in linkedEntries[day] ?? const <CalendarEntry>[])
                      _linkedRecordTile(
                        entry,
                        showKind: kind == _RecordKind.event,
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: _changingPlan ? null : () => _edit(),
          icon: const Icon(Icons.add),
          label: Text(switch (kind) {
            _RecordKind.event => '대회 기록 추가',
            _RecordKind.practice => '연습 기록 추가',
            _RecordKind.plan => '목표·일정 추가',
          }),
        ),
      ),
    );
  }

  Widget _linkedRecordTile(CalendarEntry entry, {required bool showKind}) {
    final detail = [
      if (showKind) entry.kind.label,
      if (entry.details.isNotEmpty) entry.details,
      if (entry.note.isNotEmpty) entry.note,
    ].join(' · ');
    final calendar = widget.calendar;
    final editable = showKind && calendar != null;
    return ListTile(
      onTap: !editable
          ? null
          : () async {
              final saved = await showCalendarEditor(
                context,
                calendar: calendar,
                day: entry.day,
                entry: entry,
              );
              if (saved != null && mounted) {
                setState(() => _selectedDay = saved);
              }
            },
      trailing: editable ? const Icon(Icons.edit_outlined) : null,
      leading: Icon(
        showKind ? Icons.sports_tennis : Icons.sticky_note_2_outlined,
        color: RallyDesign.green,
      ),
      title: Text(entry.title),
      subtitle: detail.isEmpty ? null : Text(detail),
    );
  }

  Widget _recordCard(_Record row) {
    String title;
    String summary;
    final date = _text(row, 'date');
    final memo = _text(row, 'memo');
    switch (widget.kind) {
      case _RecordKind.event:
        title = _text(row, 'title');
        final sport = _text(row, 'sport');
        final partner = _text(row, 'partner');
        final sets = _readScores(row);
        final scores = [
          for (var index = 0; index < sets.length; index++)
            if (sets[index][0] != null && sets[index][1] != null)
              '${index + 1}세트 ${sets[index][0]}:${sets[index][1]}',
        ].join(' / ');
        summary =
            '$date · ${_text(row, 'division')}\n'
            '$sport · ${_text(row, 'age')} · ${_text(row, 'grade')}\n'
            '${_number(row, 'wins')}승 ${_number(row, 'losses')}패'
            '${sport != '단식' && partner.isNotEmpty ? ' · 파트너 $partner' : ''}'
            '${scores.isEmpty ? '' : '\n세트 점수 · $scores'}';
      case _RecordKind.practice:
        final drill = _text(row, 'drill');
        title = _text(row, 'title').trim();
        if (title.isEmpty) title = drill;
        final attempts = _number(row, 'attempts');
        final successes = _number(row, 'successes');
        summary =
            '$date · $drill · ${_number(row, 'minutes')}분\n'
            '$attempts회 중 $successes회 성공 · ${_rate(successes, attempts)}';
      case _RecordKind.plan:
        title = _text(row, 'title');
        final done = row['done'] == true;
        final now = DateTime.now();
        final day = DateTime.parse(date);
        final offset = DateTime.utc(
          day.year,
          day.month,
          day.day,
        ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
        final status = done
            ? '완료'
            : offset < 0
            ? '기한 지남'
            : offset == 0
            ? '오늘'
            : 'D-$offset';
        summary = '$date · ${_text(row, 'planType')} · $status';
    }
    return Card(
      color: RallyDesign.surface,
      child: ListTile(
        title: Text(title),
        subtitle: Text(memo.isEmpty ? summary : '$summary\n$memo'),
        trailing: switch (widget.kind) {
          _RecordKind.event => Chip(label: Text(_text(row, 'round'))),
          _RecordKind.plan => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: row['done'] == true,
                semanticLabel: '일정 완료',
                onChanged: _changingPlan ? null : (_) => _changePlan(row),
              ),
              IconButton(
                tooltip: '일정 삭제',
                icon: const Icon(Icons.delete_outline),
                onPressed: _changingPlan
                    ? null
                    : () => _changePlan(row, delete: true),
              ),
            ],
          ),
          _RecordKind.practice => const Icon(Icons.chevron_right),
        },
        onTap: _changingPlan ? null : () => _edit(row),
      ),
    );
  }
}

class _Field {
  const _Field(
    this.key,
    this.label, {
    this.options,
    this.integer = false,
    this.minimum = 0,
    this.date = false,
    this.birthday = false,
    this.requiredValue = true,
    this.lines = 1,
    this.limit,
    this.keyboard,
  });

  final String key;
  final String label;
  final List<String>? options;
  final bool integer;
  final int minimum;
  final bool date;
  final bool birthday;
  final bool requiredValue;
  final int lines;
  final int? limit;
  final TextInputType? keyboard;
}

class _EntryForm extends StatefulWidget {
  const _EntryForm({
    required this.title,
    required this.fields,
    required this.initial,
    required this.save,
    this.leadingFields = const [],
    this.editAvatar = false,
    this.editScores = false,
  });

  final bool editAvatar;
  final bool editScores;
  final String title;
  final List<_Field> fields;
  final List<_Field> leadingFields;
  final _Record initial;
  final Future<void> Function(_Record) save;

  @override
  State<_EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<_EntryForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _inputs;
  late final _Record _values;
  late final List<List<int?>> _scores;
  int _scorePhotoVersion = 0;
  bool _saving = false;
  bool _pickingAvatar = false;

  // 화면 상단의 급수와 아래의 기본 정보를 같은 폼에서 검증하고 저장합니다.
  Iterable<_Field> get _allFields => [
    ...widget.leadingFields,
    ...widget.fields,
  ];

  @override
  void initState() {
    super.initState();
    _values = Map.of(widget.initial);
    _scores = _readScores(_values);
    _inputs = {
      for (final field in _allFields)
        if (field.options == null)
          field.key: TextEditingController(text: _text(_values, field.key)),
    };
  }

  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(_Field field) async {
    final now = DateTime.now();
    final first = DateTime(1900);
    final last = field.birthday ? now : DateTime(now.year + 10, 12, 31);
    final input = _inputs[field.key]!;
    var initial = DateTime.tryParse(input.text) ?? now;
    if (initial.isBefore(first) || initial.isAfter(last)) initial = now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (mounted && date != null) input.text = _dateText(date);
  }

  Future<void> _pickAvatar() async {
    if (_saving || _pickingAvatar) return;
    setState(() => _pickingAvatar = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 85,
      );
      if (photo == null || !mounted) return;
      if (await photo.length() > 5 * 1024 * 1024) {
        if (mounted) _message(context, '프로필 사진은 5MB 이하로 선택해 주세요.');
        return;
      }
      final bytes = await photo.readAsBytes();
      if (mounted) setState(() => _values['avatarPhoto'] = bytes);
    } catch (_) {
      if (mounted) _message(context, '프로필 사진을 가져오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  Future<void> _pickEmoji() async {
    const emojis = ['🏸', '😃', '🔥', '💪', '🏆', '⭐', '🐣', '🎯', '💚', '⚡'];
    final result = await showGlassPopupDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('프로필 이모티콘'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final emoji in emojis)
              OutlinedButton(
                onPressed: () => Navigator.of(dialogContext).pop(emoji),
                child: Text(
                  emoji,
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.titleSize,
                    fontWeight: AppText.titleWeight,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(''),
            child: const Text('이모티콘 제거'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('취소'),
          ),
        ],
      ),
    );
    if (mounted && result != null) {
      setState(() => _values['avatarEmoji'] = result);
    }
  }

  Future<void> _submit() async {
    if (_saving || _pickingAvatar || !_form.currentState!.validate()) return;
    final values = <String, dynamic>{};
    for (final field in _allFields) {
      if (field.key == 'partner' && _values['sport'] == '단식') continue;
      if (field.options != null) {
        values[field.key] = _values[field.key];
      } else {
        final text = _inputs[field.key]!.text.trim();
        values[field.key] = field.integer ? int.parse(text) : text;
      }
    }
    if (widget.editAvatar) {
      values['avatarPhoto'] = _values['avatarPhoto'];
      values['avatarEmoji'] = _text(_values, 'avatarEmoji');
    }
    if (widget.editScores) {
      for (final score in _scores) {
        final mine = score[0];
        final opponent = score[1];
        if (mine == null && opponent == null) continue;
        if (mine == null || opponent == null || mine == opponent) {
          _message(context, '세트마다 두 점수를 모두 선택하고 동점은 확인해 주세요.');
          return;
        }
      }
      values['setScores'] = _scores.map((pair) => List<int?>.of(pair)).toList();
    }
    if (values.containsKey('attempts') &&
        _number(values, 'successes') > _number(values, 'attempts')) {
      _message(context, '성공 횟수는 총 횟수보다 클 수 없습니다.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.save(values);
      if (mounted) Navigator.of(context).pop();
    } on MyPageProfileCancelled {
      // 비밀번호 확인을 취소하면 입력한 내용을 유지합니다.
    } on MyPageProfileException catch (error) {
      if (mounted) _message(context, error.message);
    } catch (_) {
      if (mounted) _message(context, '기록을 저장하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(widget.title),
      actions: [
        IconButton(
          tooltip: '닫기',
          onPressed: _saving ? null : () => Navigator.maybePop(context),
          icon: const Icon(Icons.close),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: Form(
      key: _form,
      child: ListView(
        shrinkWrap: isInGlassPopup(context),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
        children: [
          for (final field in widget.leadingFields) _paddedInput(field),
          if (widget.editAvatar) ...[
            _ProfileFlipCard(
              profile: _values,
              nickname: _inputs['nickname']!.text,
              intro: _inputs['intro']!.text,
            ),
            const SizedBox(height: 6),
            const Text('카드를 누르는 동안 전국 급수를 볼 수 있어요.'),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _saving || _pickingAvatar ? null : _pickAvatar,
                  child: const Text('사진 선택'),
                ),
                OutlinedButton(
                  onPressed: _saving || _pickingAvatar ? null : _pickEmoji,
                  child: const Text('이모티콘 선택'),
                ),
                if (_values['avatarPhoto'] != null)
                  TextButton(
                    onPressed: _saving || _pickingAvatar
                        ? null
                        : () => setState(() => _values.remove('avatarPhoto')),
                    child: const Text('사진 제거'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          for (final field in widget.fields)
            if (field.key != 'partner' ||
                _values['sport'] == '복식' ||
                _values['sport'] == '혼합복식')
              _paddedInput(field),
          if (widget.editScores) ...[
            Text(
              '경기 세트 점수 (선택)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('대회 전체 승·패와 별도로, 기록할 경기의 세트 점수를 고르세요.'),
            const SizedBox(height: 10),
            ScorePhotoInput(
              maxPairs: _scores.length,
              enabled: !_saving,
              onRead: (pairs) => setState(() {
                for (final (index, pair) in pairs.indexed) {
                  _scores[index] = [pair.$1, pair.$2];
                }
                _scorePhotoVersion++;
              }),
            ),
            for (var index = 0; index < _scores.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    SizedBox(width: 42, child: Text('${index + 1}세트')),
                    Expanded(child: _scoreSelect(index, 0, '내 점수')),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(':'),
                    ),
                    Expanded(child: _scoreSelect(index, 1, '상대 점수')),
                  ],
                ),
              ),
          ],
        ],
      ),
    ),
    bottomNavigationBar: ColoredBox(
      color: RallyDesign.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: Row(
          children: [
            OutlinedButton(
              onPressed: _saving ? null : () => Navigator.maybePop(context),
              child: const Text('취소'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: _saving || _pickingAvatar ? null : _submit,
                child: Text(_saving ? '저장 중…' : '저장하기'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _scoreSelect(int index, int side, String label) => glassFormField(
    context,
    label: label,
    maxWidth: 132,
    builder: (inlineLabel) => DropdownButtonFormField<int>(
      key: ValueKey((index, side, _scorePhotoVersion)),
      initialValue: _scores[index][side] ?? -1,
      isExpanded: true,
      menuMaxHeight: 280,
      decoration: InputDecoration(
        labelText: inlineLabel,
        border: const OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem(value: -1, child: Text('미입력')),
        for (var score = 0; score <= 30; score++)
          DropdownMenuItem(value: score, child: Text('$score')),
      ],
      onChanged: _saving
          ? null
          : (value) {
              _scores[index][side] = value == -1 ? null : value;
            },
    ),
  );

  Widget _paddedInput(_Field field) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: glassFormField(
      context,
      label: field.label,
      maxWidth: field.options == null ? null : 192,
      builder: (label) => _input(field, label),
    ),
  );

  Widget _input(_Field field, String? label) {
    final decoration = InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
      suffixIcon: field.date ? const Icon(Icons.calendar_today_outlined) : null,
    );
    if (field.options case final options?) {
      final selected = _text(_values, field.key);
      return DropdownButtonFormField<String>(
        initialValue: options.contains(selected) ? selected : null,
        decoration: decoration,
        isExpanded: true,
        menuMaxHeight: 280,
        items: [
          for (final option in options)
            DropdownMenuItem(
              value: option,
              child: Text(option, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _saving
            ? null
            : (value) => setState(() => _values[field.key] = value),
        validator: (value) =>
            field.requiredValue && value == null ? '선택해 주세요.' : null,
      );
    }

    return TextFormField(
      controller: _inputs[field.key],
      // 프로필 관리에서 닉네임과 소개를 입력하는 즉시 위 카드에 반영합니다.
      onChanged:
          widget.editAvatar && (field.key == 'nickname' || field.key == 'intro')
          ? (_) => setState(() {})
          : null,
      decoration: decoration,
      enabled: !_saving,
      readOnly: field.date,
      onTap: field.date ? () => _pickDate(field) : null,
      keyboardType: field.integer ? TextInputType.number : field.keyboard,
      maxLines: field.lines,
      maxLength: field.limit,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (field.requiredValue && text.isEmpty) return '입력해 주세요.';
        if (field.integer) {
          final number = int.tryParse(text);
          if (number == null || number < field.minimum || number > 999999) {
            return '${field.minimum}~999999 사이의 정수를 입력해 주세요.';
          }
        }
        return null;
      },
    );
  }
}

void _message(BuildContext context, String value) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
}

class _GalleryPage extends StatefulWidget {
  const _GalleryPage({required this.box});
  final Box<dynamic> box;

  @override
  State<_GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<_GalleryPage> {
  static const _itemLimit = 25 * 1024 * 1024;
  static const _galleryLimit = 80 * 1024 * 1024;
  final _picker = ImagePicker();
  String _filter = '전체';
  bool _busy = false;

  List<_Record> get _media {
    final rows = widget.box.get('media', defaultValue: <dynamic>[]) as List;
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<void> _add({required bool video}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      List<XFile> files;
      if (video) {
        final picked = await _picker.pickVideo(source: ImageSource.gallery);
        files = picked == null ? [] : [picked];
      } else {
        files = await _picker.pickMultiImage(maxWidth: 1800, imageQuality: 86);
      }
      if (files.isEmpty || !mounted) return;

      int skipped = 0;
      final items = _media;
      int total = items.fold<int>(
        0,
        (sum, item) => sum + (item['bytes'] as Uint8List).length,
      );
      for (final file in files) {
        final size = await file.length();
        if (size == 0 || size > _itemLimit || total + size > _galleryLimit) {
          skipped++;
          continue;
        }
        final bytes = await file.readAsBytes();
        if (bytes.length > _itemLimit || total + bytes.length > _galleryLimit) {
          skipped++;
          continue;
        }
        total += bytes.length;
        items.insert(0, <String, dynamic>{
          'id': DateTime.now().microsecondsSinceEpoch,
          'name': file.name,
          'kind': video ? '영상' : '사진',
          'mime': video ? _videoMime(file) : '',
          'bytes': bytes,
        });
      }
      await widget.box.put('media', items);
      if (mounted && skipped > 0) {
        _message(context, '$skipped개를 건너뛰었습니다. 파일당 25MB, 갤러리 전체 80MB까지 저장합니다.');
      }
    } catch (_) {
      if (mounted) _message(context, '사진 또는 영상을 가져오거나 저장하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _videoMime(XFile file) {
    final mime = file.mimeType;
    if (mime != null && mime.startsWith('video/')) return mime;
    return switch (file.name.split('.').last.toLowerCase()) {
      'webm' => 'video/webm',
      'mov' => 'video/quicktime',
      'm4v' => 'video/x-m4v',
      _ => 'video/mp4',
    };
  }

  Future<void> _open(_Record item) async {
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        force: true,
        builder: (_) => _MediaDetail(
          title: _text(item, 'name'),
          bytes: item['bytes'] as Uint8List,
          video: item['kind'] == '영상',
          mime: _text(item, 'mime'),
        ),
      ),
    );
  }

  Future<void> _remove(_Record item) async {
    if (_busy) return;
    final confirmed = await showGlassPopupDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('갤러리에서 삭제할까요?'),
        content: const Text('휴대폰에 있는 원본 파일은 유지됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      final items = _media.where((row) => row['id'] != item['id']).toList();
      await widget.box.put('media', items);
    } catch (_) {
      if (mounted) _message(context, '갤러리 항목을 삭제하지 못했습니다.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _media
        .where((item) => _filter == '전체' || item['kind'] == _filter)
        .toList();
    return glassPopupPage(
      context,
      appBar: AppBar(title: const Text('내 사진과 영상')),
      body: Column(
        mainAxisSize: items.isEmpty ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final filter in ['전체', '사진', '영상'])
                ChoiceChip(
                  label: Text(filter),
                  selected: filter == _filter,
                  showCheckmark: false,
                  selectedColor: RallyDesign.lime,
                  labelStyle: TextStyle(
                    color: filter == _filter
                        ? RallyDesign.ink
                        : RallyDesign.text,
                  ),
                  onSelected: (_) => setState(() => _filter = filter),
                ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: Text(
                '사진, 영상 또는 캡처 이미지가 여기에 표시됩니다.',
                textAlign: TextAlign.center,
              ),
            )
          else
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 210,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: items.length,
                itemBuilder: (_, index) {
                  final item = items[index];
                  return Card(
                    color: RallyDesign.surface,
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        InkWell(
                          onTap: () => _open(item),
                          child: item['kind'] == '영상'
                              ? const Icon(
                                  Icons.play_circle_outline,
                                  size: 46,
                                  color: RallyDesign.green,
                                )
                              : Image.memory(
                                  item['bytes'] as Uint8List,
                                  cacheWidth: 400,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.broken_image_outlined),
                                ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: IconButton.filledTonal(
                            tooltip: '갤러리에서 삭제',
                            onPressed: _busy ? null : () => _remove(item),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : () => _add(video: false),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('사진·캡처 추가'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _add(video: true),
              icon: const Icon(Icons.video_library_outlined),
              label: const Text('영상 추가'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaDetail extends StatefulWidget {
  const _MediaDetail({
    required this.title,
    required this.bytes,
    required this.video,
    required this.mime,
  });

  final String title;
  final Uint8List bytes;
  final bool video;
  final String mime;

  @override
  State<_MediaDetail> createState() => _MediaDetailState();
}

class _MediaDetailState extends State<_MediaDetail> {
  VideoPlayerController? _controller;
  io.Directory? _temporary;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    if (widget.video) _prepare();
  }

  Future<void> _prepare() async {
    try {
      final VideoPlayerController controller;
      if (kIsWeb) {
        final uri = Uri.dataFromBytes(widget.bytes, mimeType: widget.mime);
        controller = VideoPlayerController.networkUrl(uri);
      } else {
        final cache = await getTemporaryDirectory();
        if (!mounted) return;
        final directory = await cache.createTemp('rally_video_');
        _temporary = directory;
        if (!mounted) {
          await directory.delete(recursive: true);
          return;
        }
        final extension = switch (widget.mime) {
          'video/webm' => 'webm',
          'video/quicktime' => 'mov',
          'video/x-m4v' => 'm4v',
          _ => 'mp4',
        };
        final file = io.File('${directory.path}/preview.$extension');
        await file.writeAsBytes(widget.bytes);
        if (!mounted) return;
        controller = VideoPlayerController.file(file);
      }

      _controller = controller;
      await controller.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    final temporary = _temporary;
    unawaited(_cleanup(controller, temporary));
    super.dispose();
  }

  Future<void> _cleanup(
    VideoPlayerController? controller,
    io.Directory? temporary,
  ) async {
    try {
      await controller?.dispose();
    } finally {
      if (temporary != null) {
        try {
          await temporary.delete(recursive: true);
        } on io.FileSystemException {
          // 이전 화면으로 이동한 경우 임시 파일 정리를 시도합니다.
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final Widget content;
    if (!widget.video) {
      content = InteractiveViewer(
        child: Image.memory(
          widget.bytes,
          errorBuilder: (_, _, _) {
            return const Text('이 사진 형식을 표시할 수 없습니다.');
          },
        ),
      );
    } else if (_error) {
      content = const Text('이 영상 형식은 현재 기기에서 재생할 수 없습니다.');
    } else if (controller == null || !controller.value.isInitialized) {
      content = const CircularProgressIndicator();
    } else {
      content = ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (_, state, _) {
          if (state.hasError) return const Text('영상을 재생하지 못했습니다.');
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: state.aspectRatio,
                child: VideoPlayer(controller),
              ),
              VideoProgressIndicator(controller, allowScrubbing: true),
              IconButton(
                tooltip: state.isPlaying ? '일시정지' : '재생',
                onPressed: () async {
                  if (state.isPlaying) {
                    await controller.pause();
                  } else {
                    if (state.position >= state.duration) {
                      await controller.seekTo(Duration.zero);
                    }
                    await controller.play();
                  }
                },
                icon: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow),
              ),
            ],
          );
        },
      );
    }
    return glassPopupPage(
      context,
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: content,
        ),
      ),
    );
  }
}

List<List<int?>> _readScores(_Record record) {
  final raw = record['setScores'];
  final pairs = raw is List ? raw : const [];
  return List.generate(3, (index) {
    final pair = index < pairs.length ? pairs[index] : null;
    return List<int?>.generate(2, (side) {
      final value = pair is List && side < pair.length ? pair[side] : null;
      return value is int && value >= 0 && value <= 30 ? value : null;
    });
  });
}

class _ProfileFlipCard extends StatefulWidget {
  const _ProfileFlipCard({
    required this.profile,
    required this.nickname,
    required this.intro,
  });

  final _Record profile;
  final String nickname;
  final String intro;

  @override
  State<_ProfileFlipCard> createState() => _ProfileFlipCardState();
}

class _ProfileFlipCardState extends State<_ProfileFlipCard> {
  // CSS의 transition 시간에 해당합니다. 숫자가 작을수록 빠르게 뒤집힙니다.
  static const _flipDuration = Duration(milliseconds: 280);
  // CSS의 perspective: 800px에 해당합니다. 숫자가 작을수록 원근감이 강합니다.
  static const _perspectiveDistance = 800.0;
  static const _cornerRadius = 16.0;

  // 지역 면은 앱의 녹색(_forest)을 사용합니다. 전국 면은 녹색의 보색 계열입니다.
  static const _nationalBackground = Color(0xff3e1224);
  // 전국 면 테두리와 그림자 색을 바꾸려면 이 색을 수정하세요.
  static const _nationalAccent = Color(0xffff9ec8);
  static const double _shadowOpacity = 0.45;
  static const double _shadowBlur = 16; // 클수록 빛이 넓게 퍼집니다.
  static const double _shadowSpread = 2;

  int? _activePointer;
  Offset? _pressOrigin;

  void _press(PointerDownEvent event) {
    if (_activePointer != null || (event.buttons & kPrimaryButton) == 0) return;
    setState(() {
      _activePointer = event.pointer;
      _pressOrigin = event.position;
    });
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    // 카드를 누른 채 스크롤하면 누름을 해제합니다. kTouchSlop은 Flutter의 기본 이동 기준입니다.
    if ((event.position - _pressOrigin!).distance > kTouchSlop) {
      _release(event);
    }
  }

  void _release(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    setState(() {
      _activePointer = null;
      _pressOrigin = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _press,
        onPointerMove: _move,
        onPointerUp: _release,
        onPointerCancel: _release,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: 0,
            end: _activePointer == null ? 0 : math.pi,
          ),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : _flipDuration,
          curve: Curves.easeInOut,
          builder: (context, angle, _) {
            final isNational = angle >= math.pi / 2;
            // CSS backface-visibility: hidden처럼 절반부터 반대 면을 정방향으로 그립니다.
            final faceAngle = isNational ? angle - math.pi : angle;
            return Transform(
              alignment: Alignment.center,
              transformHitTests: false, // 회전 중에도 터치 판정 범위를 고정합니다.
              transform: Matrix4.identity()
                ..setEntry(3, 2, 1 / _perspectiveDistance)
                ..rotateY(faceAngle),
              child: _face(isNational),
            );
          },
        ),
      ),
    );
  }

  Widget _face(bool isNational) {
    final label = isNational ? '전국 급수' : '지역 급수 (구)';
    final grade = isNational
        ? _text(widget.profile, 'nationalGrade').trim()
        : _localProfileGrade(widget.profile);
    final accent = isNational ? _nationalAccent : _lime;
    final nickname = widget.nickname.trim();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isNational ? _nationalBackground : _forest,
        borderRadius: BorderRadius.circular(_cornerRadius),
        border: Border.all(
          color: isNational ? accent : Colors.transparent,
          width: 2,
        ),
        // 지역 면의 boxShadow는 비웁니다. 화면에 전국 면이 보일 때만 빛이 켜집니다.
        boxShadow: isNational
            ? [
                BoxShadow(
                  color: _nationalAccent.withValues(alpha: _shadowOpacity),
                  blurRadius: _shadowBlur,
                  spreadRadius: _shadowSpread,
                ),
              ]
            : null,
      ),
      child: Padding(
        // 카드 안쪽 여백과 프로필 사진 크기는 이 구역에서 조절합니다.
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            _ProfileAvatar(profile: widget.profile, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nickname.isEmpty ? '랠리 플레이어' : nickname,
                    style: const TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.subtitleSize,
                      fontWeight: AppText.subtitleWeight,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$label · ${grade.isEmpty ? _unsetGrade : grade}',
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.itemSize,
                      fontWeight: AppText.itemWeight,
                      color: accent,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.intro.trim().isNotEmpty)
                    Text(
                      widget.intro,
                      style: const TextStyle(color: Colors.white70),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.profile, this.size = 44});
  final _Record profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bytes = profile['avatarPhoto'];
    final emoji = _text(profile, 'avatarEmoji');
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircleAvatar(
            backgroundColor: _lime,
            foregroundColor: _forest,
            child: emoji.isEmpty
                ? const Icon(Icons.sports_tennis)
                : Text(
                    emoji,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.titleSize,
                      fontWeight: AppText.titleWeight,
                    ),
                  ),
          ),
          if (bytes is Uint8List)
            ClipOval(
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if (bytes is Uint8List && emoji.isNotEmpty)
            Positioned(
              right: 0,
              bottom: 0,
              child: CircleAvatar(
                radius: size * .22,
                backgroundColor: _cream,
                child: Text(
                  emoji,
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.titleSize,
                    fontWeight: AppText.titleWeight,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
