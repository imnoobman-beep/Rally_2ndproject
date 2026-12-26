import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/activity_link_api.dart';
import '../services/guest_group_api.dart';
import '../services/match_api.dart';
import '../services/match_score.dart';
import '../services/rally_calendar.dart';
import '../services/recruitment_api.dart';
import '../widgets/calendar_prompt.dart';
import '../widgets/login_prompt.dart';
import '../widgets/shuttle_icon.dart';
import 'activity_links_section.dart';
import 'group_venue_screen.dart';
import 'score_board_screen.dart';
import 'shuttle_draw.dart';
import '../widgets/map_search_dialog.dart';
import '../widgets/match_detail_sheet.dart';
import '../widgets/match_form_sheet.dart';
import '../widgets/match_journal_sheet.dart';
import '../widgets/venue_review_sheet.dart';

class MatchTab extends StatefulWidget {
  final bool guest;
  final Color forestColor;
  final Color limeColor;
  final Color sandColor;
  final String? currentUserId;
  final RallyCalendar? calendar;

  /// 값이 바뀌면 목록을 다시 읽습니다. 다른 탭에서 바뀐 경기를 반영합니다.
  final int refresh;

  const MatchTab({
    super.key,
    this.guest = false,
    this.forestColor = const Color(0xff123e2c),
    this.limeColor = const Color(0xffd5f347),
    this.sandColor = const Color(0xfff1ead7),
    this.currentUserId,
    this.calendar,
    this.refresh = 0,
  });

  @override
  State<MatchTab> createState() => _MatchTabState();
}

class _MatchTabState extends State<MatchTab> {
  List<dynamic> _matches = [];
  List<dynamic> _reviews = [];
  bool _loading = false;
  bool _loadFailed = false;
  final Set<int> _changingParticipation = {};

  int _categoryTab = 0; // 0: 내 경기(등록·참가), 1: 경기참가, 2: 배드민턴장 리뷰
  String _venueFilter = '전체'; // 전체, 체육관, 학교, 운동장
  String _statusFilter = '전체'; // 전체, 오늘 경기, 다가오는 경기, 완료된 경기, 리뷰 대기
  final TextEditingController _reviewKeywordCtrl = TextEditingController();

  String get _userId =>
      (widget.currentUserId != null && widget.currentUserId!.trim().isNotEmpty)
      ? widget.currentUserId!.trim()
      : 'test';

  @override
  void initState() {
    super.initState();
    loadMatches();
  }

  @override
  void didUpdateWidget(covariant MatchTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) loadMatches();
  }

  @override
  void dispose() {
    _reviewKeywordCtrl.dispose();
    super.dispose();
  }

  void _loginNotice() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('로그인 후 이용할 수 있어요.'),
        persist: false,
        action: SnackBarAction(
          label: '로그인하기',
          onPressed: () => openLogin(context),
        ),
      ),
    );
  }

  Future<void> loadMatches() async {
    if (!mounted || widget.guest) return;
    final request = ++_request;
    setState(() => _loading = true);
    final results = await Future.wait([
      MatchApi.fetchMatches(memberId: _userId),
      MatchApi.fetchReviews(
        venueType: _venueFilter,
        keyword: _reviewKeywordCtrl.text.trim(),
      ),
    ]);
    if (mounted && request == _request) {
      setState(() {
        _loadFailed = results[0] == null;
        _matches = results[0] ?? _matches;
        _reviews = results[1] ?? [];
        _loading = false;
      });
    }
  }

  String _classifyVenueType(String name, String category) {
    final text = '$name $category';
    if (text.contains('학교') ||
        text.contains('초등') ||
        text.contains('중학교') ||
        text.contains('고등학교') ||
        text.contains('대학교')) {
      return '학교';
    }
    if (text.contains('운동장') ||
        text.contains('공원') ||
        text.contains('야외') ||
        text.contains('공설')) {
      return '운동장';
    }
    return '체육관';
  }

  String? _calcDDay(String? matchDateStr) {
    if (matchDateStr == null || matchDateStr.length < 10) return null;
    final parsed = DateTime.tryParse(matchDateStr.substring(0, 10));
    if (parsed == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(parsed.year, parsed.month, parsed.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return '오늘';
    if (diff > 0) return 'D-$diff';
    return '지남';
  }

  bool _isToday(String? matchDateStr) => _calcDDay(matchDateStr) == '오늘';

  bool _isMatchTimePassed(dynamic match) => isMatchOver(match);

  void _openMatchFormSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: false,
      backgroundColor: RallyDesign.background,
      builder: (_) => MatchFormSheet(
        calendar: widget.calendar,
        forestColor: widget.forestColor,
        limeColor: widget.limeColor,
        sandColor: widget.sandColor,
        userId: _userId,
        initialVenueFilter: _venueFilter,
        onSaved: () {
          if (!mounted) return;
          setState(() {
            _venueFilter = '전체';
            _statusFilter = '전체';
          });
          loadMatches();
        },
      ),
    );
  }

  void _openReviewSheet(dynamic match) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: RallyDesign.background,
      builder: (_) => VenueReviewWriterSheet(
        forestColor: widget.forestColor,
        match: match,
        userId: _userId,
        onSubmitted: () {
          if (!mounted) return;
          setState(() {
            _writing = false;
            _reviewKeywordCtrl.clear();
          });
          loadMatches();
        },
      ),
    );
  }

  Future<void> _openScoreBoard(dynamic match) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ScoreBoardScreen(
          match: match,
          userId: _userId,
          completed: _isMatchTimePassed(match),
        ),
      ),
    );
    if (saved == true && mounted) await loadMatches();
  }

  Future<void> _openJournal(dynamic match, {required bool selfReview}) async {
    if (await showMatchJournal(context, match, selfReview: selfReview) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(selfReview ? '자기 리뷰를 저장했어요.' : '활동을 저장했어요.')),
      );
      await loadMatches();
    }
  }

  void _openMatchDetailSheet(dynamic match) {
    final isCompleted =
        match['status'] == 'COMPLETED' || _isMatchTimePassed(match);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: RallyDesign.background,
      builder: (_) => MatchDetailSheet(
        forestColor: widget.forestColor,
        limeColor: widget.limeColor,
        sandColor: widget.sandColor,
        match: match,
        isCompleted: isCompleted,
        isHost: match['hostId'] == _userId,
        canAddToCalendar: match['hostId'] == _userId || match['joined'] == true,
        calendar: widget.calendar,
        userId: _userId,
        isParticipant: !widget.guest && isMatchParticipant(match, _userId),
        onScoreTap: () => _openScoreBoard(match),
        onActivityTap: () => _openJournal(match, selfReview: false),
        onSelfReviewTap: () => _openJournal(match, selfReview: true),
        onReviewTap: () => _openReviewSheet(match),
        onAnalysisTap: () => _openLinked(
          MatchAnalysisScreen(
            transport: _groups.transport,
            matchId: (match['id'] as num).toInt(),
          ),
        ),
        onVenueTap: () => _openVenue(PlaceQuery.match(match)),
        onChanged: loadMatches,
      ),
    );
  }

  RecruitmentApi get _groups =>
      widget.guest ? const GuestGroupApi() : const RecruitmentApi();

  Future<void> _openLinked(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    await loadMatches();
  }

  void _openVenue(PlaceQuery place) =>
      _openLinked(GroupVenueScreen(api: _groups, place: place));

  void _copyKakaoMapUrl(dynamic match) {
    final name = Uri.encodeComponent((match['locationName'] ?? '').toString());
    final lat = match['latitude'];
    final lng = match['longitude'];
    final url = (lat != null && lng != null && lat != 0 && lng != 0)
        ? 'https://map.kakao.com/link/map/$name,$lat,$lng'
        : 'https://map.kakao.com/link/search/$name';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('카카오맵 링크가 복사되었습니다!\n$url')));
  }

  Widget _badge(String text, {bool lime = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      margin: const EdgeInsets.only(right: 5),
      decoration: BoxDecoration(
        color: lime ? widget.limeColor : widget.forestColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppText.family,
          fontSize: AppText.detailSize,
          fontWeight: AppText.detailWeight,
          color: lime ? widget.forestColor : Colors.white,
        ),
      ),
    );
  }

  Future<void> _changeParticipation(
    Map<String, dynamic> match,
    bool joined,
  ) async {
    final id = (match['id'] as num).toInt();
    if (!_changingParticipation.add(id)) return;
    final calendar = widget.calendar;
    setState(() {});
    try {
      final add = joined || calendar == null
          ? false
          : await askToAddToCalendar(context);
      if (!mounted || add == null) return;
      final ok = joined
          ? await MatchApi.cancelJoin(id, memberId: _userId)
          : await MatchApi.joinMatch(id, memberId: _userId);
      var message = joined ? '참가 신청이 취소되었습니다.' : '경기에 참가 신청했습니다.';
      if (!ok) {
        message = '참가 상태를 변경하지 못했어요. 다시 시도해 주세요.';
      } else if (calendar != null) {
        try {
          if (joined) {
            await calendar.removeMatch(id);
          } else if (add) {
            await calendar.addMatch(id, match, CalendarKind.joined);
            message = '참가 신청을 완료하고 달력에 추가했습니다.';
          }
        } catch (_) {
          message = joined
              ? '참가는 취소됐어요. 달력에서 일정을 직접 삭제해 주세요.'
              : '참가는 완료됐어요. 경기 상세에서 달력 추가를 다시 시도해 주세요.';
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      await loadMatches();
    } finally {
      if (mounted) setState(() => _changingParticipation.remove(id));
    }
  }

  Widget _matchTile(dynamic match, {required bool isRegisterTab}) {
    final isCompleted =
        match['status'] == 'COMPLETED' || _isMatchTimePassed(match);
    final dDay = _calcDDay(match['matchDate']?.toString());
    final venueType =
        (match['venueType'] ??
                _classifyVenueType(
                  (match['locationName'] ?? '').toString(),
                  '',
                ))
            .toString();
    final isHost = match['hostId'] == _userId;
    final joined = match['joined'] == true || isHost;
    final canReview = match['canReview'] == true;
    final reviewed = match['reviewed'] == true;

    final score = MatchScore.fromMatch(match);
    final titleText = isCompleted || !score.isEmpty
        ? '${match['title'] ?? ''}  (${score.summary})'
        : (match['title'] ?? '').toString();

    return Card(
      color: widget.sandColor,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Ink(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: RallyDesign.stroke),
          gradient: RallyDesign.glassGradient,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _badge(
                  isCompleted ? '완료' : (dDay ?? '예정'),
                  lime: !isCompleted && (dDay == '오늘' || dDay == 'D-1'),
                ),
                _badge(venueType),
                _badge((match['matchType'] ?? '복식').toString()),
                Expanded(
                  child: Text(
                    matchPeopleLabel(match),
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontFamily: AppText.family,
                      fontSize: AppText.detailSize,
                      fontWeight: AppText.detailWeight,
                      color: RallyDesign.green,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _openMatchDetailSheet(match),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleText,
                          style: TextStyle(
                            fontFamily: AppText.family,
                            fontSize: AppText.itemSize,
                            fontWeight: AppText.itemWeight,
                            color: RallyDesign.green,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${match['matchDate'] ?? ''} · ${match['locationName'] ?? ''}',
                          style: const TextStyle(
                            fontFamily: AppText.family,
                            fontSize: AppText.detailSize,
                            fontWeight: AppText.detailWeight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: RallyDesign.muted),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _copyKakaoMapUrl(match),
                icon: const Icon(Icons.map_outlined, size: 15),
                label: const Text(
                  '카카오맵 링크 복사',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                  ),
                ),
              ),
            ),
            if (!isRegisterTab && isHost)
              const Text(
                '✓ 내가 등록한 경기 · 참가 확정',
                style: TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                ),
              ),
            if (!isCompleted && !isRegisterTab && !isHost) ...[
              const SizedBox(height: 6),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: joined
                      ? RallyDesign.raised
                      : RallyDesign.lime,
                  foregroundColor: joined ? RallyDesign.text : RallyDesign.ink,
                  side: BorderSide(color: widget.forestColor),
                ),
                onPressed:
                    _changingParticipation.contains(
                          (match['id'] as num).toInt(),
                        ) ||
                        (joined ? isMatchScored(match) : isMatchFull(match))
                    ? null
                    : () => _changeParticipation(
                        Map<String, dynamic>.from(match as Map),
                        joined,
                      ),
                child: Text(
                  joined
                      ? isMatchScored(match)
                            ? '✓ 참가확정 · 점수 기록됨'
                            : '✓ 참가확정 (취소하기)'
                      : isMatchFull(match)
                      ? '모집 인원이 찼어요'
                      : '참가 신청하기',
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                  ),
                ),
              ),
            ],
            if (joined && !widget.guest) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final (label, icon, action) in [
                    (
                      isCompleted ? '점수 수정' : '점수판',
                      Icons.scoreboard_outlined,
                      () => _openScoreBoard(match),
                    ),
                    if (isCompleted) ...[
                      (
                        match['activityWritten'] == true ? '활동 ✓' : '활동 쓰기',
                        Icons.edit_note,
                        () => _openJournal(match, selfReview: false),
                      ),
                      (
                        match['selfReviewed'] == true ? '자기 리뷰 ✓' : '자기 리뷰',
                        Icons.rate_review_outlined,
                        () => _openJournal(match, selfReview: true),
                      ),
                    ],
                  ])
                    ActionChip(
                      backgroundColor: RallyDesign.raised,
                      avatar: Icon(icon, size: 17, color: RallyDesign.green),
                      label: Text(
                        label,
                        style: TextStyle(
                          fontFamily: AppText.family,
                          fontSize: AppText.itemSize,
                          fontWeight: AppText.itemWeight,
                          color: RallyDesign.green,
                        ),
                      ),
                      onPressed: action,
                    ),
                ],
              ),
            ],
            if (isCompleted && canReview) ...[
              const SizedBox(height: 6),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: widget.limeColor,
                  foregroundColor: widget.forestColor,
                ),
                onPressed: () => _openReviewSheet(match),
                icon: const Icon(Icons.star_rate_rounded),
                label: const Text(
                  '경기 종료 · 별점·리뷰 작성',
                  style: TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                  ),
                ),
              ),
            ],
            if (isCompleted && reviewed) ...[
              const SizedBox(height: 6),
              const Text(
                '✓ 배드민턴장 리뷰 작성 완료',
                style: TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.detailSize,
                  fontWeight: AppText.detailWeight,
                  color: RallyDesign.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppText.family,
          fontSize: AppText.subtitleSize,
          fontWeight: AppText.subtitleWeight,
          color: RallyDesign.green,
        ),
      ),
    );
  }

  Widget _buildCategoryBar() {
    const tabs = ['내 경기', '경기 참가', '구장 리뷰'];
    return Row(
      children: List.generate(tabs.length, (i) {
        final active = _categoryTab == i;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i < tabs.length - 1 ? 6 : 0),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: active ? RallyDesign.lime : widget.sandColor,
                foregroundColor: active ? RallyDesign.ink : RallyDesign.text,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  vertical: 11,
                  horizontal: 4,
                ),
              ),
              onPressed: () {
                setState(() => _categoryTab = i);
                loadMatches();
              },
              child: Text(
                tabs[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.detailSize,
                  fontWeight: AppText.detailWeight,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  bool _writing = false;
  int _request = 0;

  Widget _chip(String text, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(text),
    showCheckmark: false,
    visualDensity: VisualDensity.compact,
    selected: selected,
    selectedColor: widget.limeColor,
    backgroundColor: RallyDesign.raised,
    labelStyle: TextStyle(
      fontFamily: AppText.family,
      fontSize: AppText.itemSize,
      fontWeight: AppText.itemWeight,
      color: selected ? RallyDesign.ink : RallyDesign.text,
    ),
    onSelected: (_) => onTap(),
  );

  Widget _venueMenu() => PopupMenuButton<String>(
    tooltip: '시설 고르기',
    initialValue: _venueFilter,
    onSelected: (value) {
      setState(() => _venueFilter = value);
      if (_categoryTab == 2) loadMatches();
    },
    itemBuilder: (_) => [
      for (final type in ['전체', '체육관', '학교', '운동장', '기타'])
        PopupMenuItem(value: type, child: Text(type)),
    ],
    child: Container(
      height: 40,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: _venueFilter == '전체' ? RallyDesign.raised : widget.limeColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: widget.forestColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _venueFilter == '전체' ? '시설' : _venueFilter,
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.itemSize,
              fontWeight: AppText.itemWeight,
              color: _venueFilter == '전체' ? RallyDesign.text : RallyDesign.ink,
            ),
          ),
          Icon(
            Icons.arrow_drop_down,
            color: _venueFilter == '전체' ? RallyDesign.text : RallyDesign.ink,
          ),
        ],
      ),
    ),
  );

  Widget _filters(bool reviews) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Wrap(
          spacing: 6,
          children: [
            if (reviews)
              for (final writing in [false, true])
                _chip(
                  writing ? '리뷰 작성' : '리뷰 조회',
                  _writing == writing,
                  () => setState(() => _writing = writing),
                )
            else
              for (final status in ['전체', '예정', '오늘', '완료'])
                _chip(
                  status,
                  _statusFilter == status,
                  () => setState(() => _statusFilter = status),
                ),
          ],
        ),
      ),
      const SizedBox(width: 6),
      _venueMenu(),
    ],
  );

  Widget _toolButton(Widget icon, String label, VoidCallback onPressed) =>
      Expanded(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            foregroundColor: RallyDesign.text,
            backgroundColor: RallyDesign.raised,
          ),
          onPressed: onPressed,
          icon: icon,
          label: Text(label),
        ),
      );

  /// 목록이 비었거나 불러오지 못했을 때 다음에 할 일을 함께 보여 줍니다.
  Widget _emptyCard(
    IconData icon,
    String text,
    String? action,
    VoidCallback onTap,
  ) => Container(
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
    decoration: BoxDecoration(
      color: widget.sandColor,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        Icon(icon, size: 36, color: RallyDesign.green),
        const SizedBox(height: 10),
        Text(text, textAlign: TextAlign.center),
        if (action != null)
          TextButton(
            onPressed: onTap,
            child: Text(
              action,
              style: TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.itemSize,
                fontWeight: AppText.itemWeight,
                color: RallyDesign.green,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _emptyMatches() {
    // 비회원은 경기를 조회하지 않으므로 경기가 없다고 안내하지 않습니다.
    if (widget.guest) {
      return _emptyCard(
        Icons.lock_outline,
        '로그인하면 경기를 보고 참가할 수 있어요.',
        '로그인하기',
        () => openLogin(context),
      );
    }
    if (_statusFilter != '전체' || _venueFilter != '전체') {
      return _emptyCard(
        Icons.filter_alt_off_outlined,
        '선택한 조건에 맞는 경기가 없습니다.',
        '전체 보기',
        () => setState(() {
          _statusFilter = '전체';
          _venueFilter = '전체';
        }),
      );
    }
    return _categoryTab == 0
        ? _emptyCard(
            Icons.sports_tennis,
            '아직 등록하거나 참가한 경기가 없어요.',
            '참가할 경기 찾기',
            () => setState(() => _categoryTab = 1),
          )
        : _emptyCard(Icons.sports_tennis, '등록된 경기가 없어요.', null, () {});
  }

  Future<void> _preview() async {
    await showDialog(
      context: context,
      builder: (_) => MapSearchDialog(
        forestColor: widget.forestColor,
        limeColor: widget.limeColor,
        initialVenueType: _venueFilter,
        preview: true,
        onOpenVenue: (place) => _openVenue(
          PlaceQuery(
            name: '${place['name']}',
            address: '${place['address']}',
            placeId: '${place['placeId'] ?? ''}',
            latitude: (place['lat'] as num?)?.toDouble(),
            longitude: (place['lng'] as num?)?.toDouble(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reviews = _categoryTab == 2;
    final listing = _matches.where((m) {
      final type =
          m['venueType'] ??
          _classifyVenueType(m['locationName']?.toString() ?? '', '');
      if (_venueFilter != '전체' && _venueFilter != type) return false;
      if (reviews) return m['canReview'] == true;
      if (_categoryTab == 0 && !isMatchParticipant(m, _userId)) return false;
      return _statusFilter != '오늘' || _isToday(m['matchDate']?.toString());
    }).toList();
    bool done(dynamic m) => m['status'] == 'COMPLETED' || _isMatchTimePassed(m);
    final upcoming = listing.where((m) => !done(m)).toList();
    final past = listing.where(done).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!reviews) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const ShuttleIcon(),
            title: const Text('셔틀콕 돌림판', style: AppText.item),
            subtitle: const Text('단식·복식 팀 배정과 첫 서브 추첨'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ShuttleDraw()),
            ),
          ),
          const SizedBox(height: 8),
        ],
        _buildCategoryBar(),
        const SizedBox(height: 14),
        if (!reviews) ...[
          if (_categoryTab == 0) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                backgroundColor: RallyDesign.lime,
                foregroundColor: RallyDesign.ink,
                textStyle: const TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                ),
              ),
              onPressed: widget.guest ? _loginNotice : _openMatchFormSheet,
              icon: const Icon(Icons.add),
              label: const Text('새 경기 등록'),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              _toolButton(
                const Icon(Icons.map_outlined, size: 19),
                '지도 보기',
                widget.guest ? _loginNotice : _preview,
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        _filters(reviews),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadFailed && (!reviews || _writing))
          _emptyCard(
            Icons.cloud_off_outlined,
            '경기 목록을 불러오지 못했어요.\n서버 연결을 확인해 주세요.',
            '다시 불러오기',
            loadMatches,
          )
        else if (reviews && !_writing)
          VenueReviewListSection(
            forestColor: widget.forestColor,
            sandColor: widget.sandColor,
            reviews: _reviews,
            keywordCtrl: _reviewKeywordCtrl,
            onSearch: loadMatches,
          )
        else if (reviews) ...[
          _sectionTitle('작성 가능한 경기 (${listing.length})'),
          if (listing.isEmpty)
            const Text('직접 등록하거나 참가한 경기가 끝나면 리뷰를 작성할 수 있어요.'),
          for (final m in listing)
            Card(
              color: widget.sandColor,
              elevation: 0,
              child: ListTile(
                title: Text(m['locationName'] ?? ''),
                subtitle: Text(m['matchDate'] ?? ''),
                trailing: TextButton(
                  onPressed: () => _openReviewSheet(m),
                  child: const Text('리뷰 작성'),
                ),
              ),
            ),
        ] else ...[
          if (_statusFilter != '완료' &&
              (upcoming.isNotEmpty || _statusFilter == '예정')) ...[
            _sectionTitle('예정된 경기 (${upcoming.length})'),
            for (final m in upcoming)
              _matchTile(m, isRegisterTab: _categoryTab == 0),
          ],
          if (_statusFilter != '예정' &&
              (past.isNotEmpty || _statusFilter == '완료')) ...[
            _sectionTitle('완료된 경기 (${past.length})'),
            for (final m in past)
              _matchTile(m, isRegisterTab: _categoryTab == 0),
          ],
          if ((_statusFilter == '완료'
                  ? past
                  : _statusFilter == '예정'
                  ? upcoming
                  : listing)
              .isEmpty)
            _emptyMatches(),
        ],
        const SizedBox(height: 72),
      ],
    );
  }
}
