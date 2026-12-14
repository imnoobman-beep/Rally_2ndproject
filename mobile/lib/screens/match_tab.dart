import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';
import '../widgets/map_search_dialog.dart';

class MatchTab extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final Color sandColor;

  const MatchTab({
    super.key,
    this.forestColor = const Color(0xff123e2c),
    this.limeColor = const Color(0xffd5f347),
    this.sandColor = const Color(0xfff1ead7),
  });

  @override
  State<MatchTab> createState() => _MatchTabState();
}

class _MatchTabState extends State<MatchTab> {
  List<dynamic> _matches = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    loadMatches();
  }

  Future<void> loadMatches() async {
    setState(() => _loading = true);
    final list = await MatchApi.fetchMatches();
    if (mounted) {
      setState(() {
        _matches = list;
        _loading = false;
      });
    }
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

  Widget _matchTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap, {
    String? badgeText,
    bool highlightBadge = false,
  }) {
    return Card(
      color: widget.sandColor,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: widget.forestColor.withValues(alpha: 0.1),
          child: Icon(icon, color: widget.forestColor, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: widget.forestColor,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeText != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: highlightBadge ? widget.limeColor : widget.forestColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: highlightBadge ? widget.forestColor : Colors.white,
                  ),
                ),
              ),
            Icon(Icons.chevron_right, color: widget.forestColor),
          ],
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 9),
      child: Text(
        text,
        style: TextStyle(
          color: widget.forestColor,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  List<dynamic> _filterBadmintonPlaces(List<dynamic> docs) {
    return docs.where((p) {
      final cat = (p['category_name'] ?? '').toString();
      final name = (p['place_name'] ?? '').toString();
      if (cat.contains('스포츠용품') || cat.contains('판매')) return false;
      return cat.contains('체육관') ||
          cat.contains('스포츠') ||
          cat.contains('배드민턴') ||
          name.contains('배드민턴') ||
          name.contains('체육관') ||
          name.contains('구장');
    }).toList();
  }

  void _openMatchFormSheet({Map<String, dynamic>? existingMatch}) {
    final isEdit = existingMatch != null;
    final forest = widget.forestColor;
    final titleCtrl = TextEditingController(
      text: isEdit ? (existingMatch['title'] ?? '') : '',
    );
    final placeQueryCtrl = TextEditingController(
      text: isEdit ? (existingMatch['locationName'] ?? '') : '',
    );

    String matchType = isEdit ? (existingMatch['matchType'] ?? '복식') : '복식';
    DateTime selectedDate = DateTime.now();
    TimeOfDay selectedTime = const TimeOfDay(hour: 19, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 21, minute: 0);

    if (isEdit && (existingMatch['matchDate'] ?? '').toString().length >= 16) {
      final raw = existingMatch['matchDate'].toString();
      final d = DateTime.tryParse(raw.substring(0, 10));
      if (d != null) selectedDate = d;
      final sh = int.tryParse(raw.substring(11, 13));
      final sm = int.tryParse(raw.substring(14, 16));
      if (sh != null && sm != null) {
        selectedTime = TimeOfDay(hour: sh, minute: sm);
        endTime = TimeOfDay(hour: (sh + 2) % 24, minute: sm);
      }
      if (raw.contains('~') && raw.length >= 24) {
        final eh = int.tryParse(raw.substring(19, 21));
        final em = int.tryParse(raw.substring(22, 24));
        if (eh != null && em != null) {
          endTime = TimeOfDay(hour: eh, minute: em);
        }
      }
    }

    List<dynamic> placeResults = [];
    bool searchingPlace = false;
    String selectedPlaceName = isEdit
        ? (existingMatch['locationName'] ?? '')
        : '';
    String selectedPlaceAddress = isEdit
        ? (existingMatch['locationAddress'] ?? '')
        : '';
    double? selectedLat = isEdit
        ? double.tryParse('${existingMatch['latitude'] ?? ''}')
        : null;
    double? selectedLng = isEdit
        ? double.tryParse('${existingMatch['longitude'] ?? ''}')
        : null;

    String formatOnlyDate() {
      const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
      final y = selectedDate.year;
      final m = selectedDate.month.toString().padLeft(2, '0');
      final d = selectedDate.day.toString().padLeft(2, '0');
      final w = weekdays[selectedDate.weekday - 1];
      return '$y-$m-$d ($w)';
    }

    String formatTime(TimeOfDay t) {
      final hh = t.hour.toString().padLeft(2, '0');
      final mm = t.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }

    String formatDateTime() {
      final y = selectedDate.year;
      final m = selectedDate.month.toString().padLeft(2, '0');
      final d = selectedDate.day.toString().padLeft(2, '0');
      return '$y-$m-$d ${formatTime(selectedTime)} ~ ${formatTime(endTime)}';
    }

    // 날짜(NEXT) -> 시작 시간(NEXT) -> 종료 시간(DONE) 연속 선택 흐름
    Future<void> pickDateAndTimes(
      BuildContext ctx,
      StateSetter setSheetState,
    ) async {
      final pickedDate = await showDatePicker(
        context: ctx,
        initialDate: selectedDate,
        firstDate: DateTime(2024),
        lastDate: DateTime(2030),
        helpText: '1단계 · 경기 날짜 선택',
        confirmText: 'NEXT',
        cancelText: '취소',
      );
      if (pickedDate == null || !ctx.mounted) return;
      setSheetState(() => selectedDate = pickedDate);

      final pickedStart = await showTimePicker(
        context: ctx,
        initialTime: selectedTime,
        helpText: '2단계 · 시작 시간 선택',
        confirmText: 'NEXT',
        cancelText: '취소',
      );
      if (pickedStart == null || !ctx.mounted) return;
      final autoEnd = TimeOfDay(
        hour: (pickedStart.hour + 2) % 24,
        minute: pickedStart.minute,
      );
      setSheetState(() {
        selectedTime = pickedStart;
        endTime = autoEnd;
      });

      final pickedEnd = await showTimePicker(
        context: ctx,
        initialTime: autoEnd,
        helpText: '3단계 · 종료 시간 선택',
        confirmText: 'DONE',
        cancelText: '유지',
      );
      if (pickedEnd != null) {
        setSheetState(() => endTime = pickedEnd);
      }
    }

    Future<void> searchPlaceByKeyword(
      String input,
      StateSetter setSheetState,
    ) async {
      final raw = input.trim();
      if (raw.isEmpty) return;
      final kw = raw.contains('배드민턴') ? raw : '$raw 배드민턴';
      setSheetState(() => searchingPlace = true);
      final res = await MatchApi.searchPlaces(kw);
      final filtered = _filterBadmintonPlaces(res);
      setSheetState(() {
        placeResults = filtered;
        searchingPlace = false;
      });
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xfff7f6f0),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isEdit ? '예정된 경기 수정' : '새 경기 등록',
                    style: Theme.of(ctx).textTheme.headlineSmall
                        ?.copyWith(color: forest, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  // 1. 경기 제목
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: '경기 제목',
                      hintText: '예: 토요 복식 연습',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 2. 경기 유형
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: widget.sandColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '경기 유형',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: forest,
                          ),
                        ),
                        const Spacer(),
                        ChoiceChip(
                          label: const Text('단식'),
                          selected: matchType == '단식',
                          selectedColor: widget.limeColor,
                          onSelected: (_) =>
                              setSheetState(() => matchType = '단식'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('복식'),
                          selected: matchType == '복식',
                          selectedColor: widget.limeColor,
                          onSelected: (_) =>
                              setSheetState(() => matchType = '복식'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 3. 일정 설정 카드 (1줄: 날짜 선택 -> NEXT 흐름 / 2줄: 시작·종료 개별 조정)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: widget.sandColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: forest,
                            backgroundColor: Colors.white,
                            side: BorderSide(color: forest),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => pickDateAndTimes(ctx, setSheetState),
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: Text(
                            '날짜: ${formatOnlyDate()}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: forest,
                                  backgroundColor: Colors.white,
                                  side: BorderSide(
                                    color: forest.withValues(alpha: 0.4),
                                  ),
                                ),
                                onPressed: () async {
                                  final pickedStart = await showTimePicker(
                                    context: ctx,
                                    initialTime: selectedTime,
                                    helpText: '시작 시간 선택',
                                    confirmText: 'NEXT',
                                  );
                                  if (pickedStart == null || !ctx.mounted) {
                                    return;
                                  }
                                  final autoEnd = TimeOfDay(
                                    hour: (pickedStart.hour + 2) % 24,
                                    minute: pickedStart.minute,
                                  );
                                  setSheetState(() {
                                    selectedTime = pickedStart;
                                    endTime = autoEnd;
                                  });
                                  final pickedEnd = await showTimePicker(
                                    context: ctx,
                                    initialTime: autoEnd,
                                    helpText: '종료 시간 선택',
                                    confirmText: 'DONE',
                                  );
                                  if (pickedEnd != null) {
                                    setSheetState(() => endTime = pickedEnd);
                                  }
                                },
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 18,
                                ),
                                label: Text('시작 ${formatTime(selectedTime)}'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: forest,
                                  backgroundColor: Colors.white,
                                  side: BorderSide(
                                    color: forest.withValues(alpha: 0.4),
                                  ),
                                ),
                                onPressed: () async {
                                  final pickedEnd = await showTimePicker(
                                    context: ctx,
                                    initialTime: endTime,
                                    helpText: '종료 시간 선택',
                                    confirmText: 'DONE',
                                  );
                                  if (pickedEnd != null) {
                                    setSheetState(() => endTime = pickedEnd);
                                  }
                                },
                                icon: const Icon(Icons.stop_rounded, size: 18),
                                label: Text('종료 ${formatTime(endTime)}'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 4. 체육관 / 장소 검색 + 지도 검색
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: placeQueryCtrl,
                          decoration: const InputDecoration(
                            labelText: '체육관 / 장소 검색',
                            hintText: '예: 수원, 강남, 화성',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (val) =>
                              searchPlaceByKeyword(val, setSheetState),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: forest,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 16,
                          ),
                        ),
                        onPressed: () => searchPlaceByKeyword(
                          placeQueryCtrl.text,
                          setSheetState,
                        ),
                        child: const Text('검색'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: forest,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: forest),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () async {
                      final picked = await showDialog(
                        context: ctx,
                        builder: (_) => MapSearchDialog(
                          forestColor: widget.forestColor,
                          limeColor: widget.limeColor,
                        ),
                      );
                      if (picked != null) {
                        setSheetState(() {
                          selectedPlaceName = picked['name'];
                          selectedPlaceAddress = picked['address'];
                          selectedLat = picked['lat'];
                          selectedLng = picked['lng'];
                          placeQueryCtrl.text = picked['name'] ?? '';
                          placeResults = [];
                        });
                      }
                    },
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('지도에서 배드민턴장 검색'),
                  ),
                  const SizedBox(height: 8),
                  if (searchingPlace)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (selectedPlaceName.isNotEmpty)
                    Card(
                      color: widget.sandColor,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: forest.withValues(alpha: 0.25)),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.place, color: forest),
                        title: Text(
                          selectedPlaceName,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: forest,
                          ),
                        ),
                        subtitle: Text(selectedPlaceAddress),
                      ),
                    ),
                  if (placeResults.isNotEmpty)
                    Container(
                      constraints: const BoxConstraints(maxHeight: 180),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.black12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: placeResults.length > 5
                            ? 5
                            : placeResults.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final p = placeResults[i];
                          final name = p['place_name'] ?? '';
                          final addr =
                              (p['road_address_name'] != null &&
                                  p['road_address_name'].toString().isNotEmpty)
                              ? p['road_address_name']
                              : (p['address_name'] ?? '');
                          return ListTile(
                            dense: true,
                            title: Text(name),
                            subtitle: Text(addr),
                            onTap: () {
                              setSheetState(() {
                                selectedPlaceName = name;
                                selectedPlaceAddress = addr;
                                selectedLat = double.tryParse(
                                  p['y']?.toString() ?? '',
                                );
                                selectedLng = double.tryParse(
                                  p['x']?.toString() ?? '',
                                );
                                placeQueryCtrl.text = name;
                                placeResults = [];
                              });
                            },
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 18),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: forest,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      if (titleCtrl.text.trim().isEmpty ||
                          selectedPlaceName.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('경기 제목을 입력하고 장소를 선택해 주세요.'),
                          ),
                        );
                        return;
                      }
                      final payload = {
                        'title': titleCtrl.text.trim(),
                        'matchDate': formatDateTime(),
                        'matchType': matchType,
                        'locationName': selectedPlaceName,
                        'locationAddress': selectedPlaceAddress,
                        'latitude': selectedLat,
                        'longitude': selectedLng,
                      };

                      final ok = isEdit
                          ? await MatchApi.updateMatch(
                              existingMatch['id'],
                              payload,
                            )
                          : await MatchApi.createMatch(payload);

                      if (ok && ctx.mounted) {
                        Navigator.pop(ctx);
                        await loadMatches();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isEdit ? '경기 정보가 수정되었습니다!' : '경기가 등록되었습니다!',
                              ),
                            ),
                          );
                        }
                      }
                    },
                    child: Text(isEdit ? '수정 내용 저장하기' : '경기 등록하기'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openKakaoMap(Map<String, dynamic> match) {
    final name = Uri.encodeComponent((match['locationName'] ?? '').toString());
    final lat = match['latitude'];
    final lng = match['longitude'];
    final url = (lat != null && lng != null && lat != 0 && lng != 0)
        ? 'https://map.kakao.com/link/map/$name,$lat,$lng'
        : 'https://map.kakao.com/link/search/$name';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('카카오맵 링크가 복사되었습니다! 주소창에 붙여넣어 이동하세요.\n$url')),
    );
  }

  void _openMatchDetailSheet(Map<String, dynamic> match) {
    final forest = widget.forestColor;
    final myScoreCtrl = TextEditingController(
      text: (match['myScore'] ?? 0).toString(),
    );
    final oppScoreCtrl = TextEditingController(
      text: (match['opponentScore'] ?? 0).toString(),
    );
    final isCompleted = match['status'] == 'COMPLETED';
    final int myScore = match['myScore'] ?? 0;
    final int oppScore = match['opponentScore'] ?? 0;

    String resultBadge = '예정된 경기';
    if (isCompleted) {
      if (myScore > oppScore) {
        resultBadge = '승리 · WIN';
      } else if (myScore < oppScore) {
        resultBadge = '패배 · LOSE';
      } else {
        resultBadge = '무승부 · DRAW';
      }
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xfff7f6f0),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 28,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isCompleted && myScore > oppScore
                                  ? widget.limeColor
                                  : forest,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              resultBadge,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: isCompleted && myScore > oppScore
                                    ? forest
                                    : Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            match['title'] ?? '',
                            style: Theme.of(ctx).textTheme.headlineSmall
                                ?.copyWith(
                                  color: forest,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (!isCompleted)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: forest,
                          side: BorderSide(color: forest),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openMatchFormSheet(existingMatch: match);
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('수정'),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Card(
                  color: widget.sandColor,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _infoRow(
                          Icons.schedule,
                          '일시',
                          '${match['matchDate'] ?? ''}',
                        ),
                        const SizedBox(height: 8),
                        _infoRow(
                          Icons.sports_tennis,
                          '유형',
                          '${match['matchType'] ?? ''}',
                        ),
                        const SizedBox(height: 8),
                        _infoRow(
                          Icons.stadium_outlined,
                          '장소',
                          '${match['locationName'] ?? ''}',
                        ),
                        if ((match['locationAddress'] ?? '')
                            .toString()
                            .isNotEmpty) ...[
                          const SizedBox(height: 6),
                          _infoRow(
                            Icons.place_outlined,
                            '주소',
                            '${match['locationAddress']}',
                          ),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: forest,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: forest.withValues(alpha: 0.3),
                            ),
                          ),
                          onPressed: () => _openKakaoMap(match),
                          icon: const Icon(Icons.map_outlined, size: 16),
                          label: const Text('카카오맵 링크 복사'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (isCompleted)
                  Card(
                    color: widget.sandColor,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: forest.withValues(alpha: 0.25)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 14,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '최종 스코어   나 ',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: forest,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: widget.limeColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$myScore  :  $oppScore',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: forest,
                              ),
                            ),
                          ),
                          Text(
                            '  상대',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  Text(
                    '경기 결과(스코어) 기록하기',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: forest,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: myScoreCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '내 점수',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          ':',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: forest,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: oppScoreCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '상대 점수',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.limeColor,
                      foregroundColor: forest,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      final my = int.tryParse(myScoreCtrl.text) ?? 0;
                      final opp = int.tryParse(oppScoreCtrl.text) ?? 0;
                      final ok = await MatchApi.finishMatch(
                        match['id'],
                        my,
                        opp,
                      );
                      if (ok && ctx.mounted) {
                        Navigator.pop(ctx);
                        await loadMatches();
                      }
                    },
                    child: const Text(
                      '스코어 저장하고 완료 처리',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () async {
                    final ok = await MatchApi.deleteMatch(match['id']);
                    if (ok && ctx.mounted) {
                      Navigator.pop(ctx);
                      await loadMatches();
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('이 경기 삭제'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: widget.forestColor),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: widget.forestColor,
          ),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(color: Colors.black87)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheduled = _matches
        .where((m) => m['status'] != 'COMPLETED')
        .toList();
    final completed = _matches
        .where((m) => m['status'] == 'COMPLETED')
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: widget.forestColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: () => _openMatchFormSheet(),
          icon: const Icon(Icons.add),
          label: const Text('새 경기 등록'),
        ),
        _sectionTitle('예정된 경기 (${scheduled.length})'),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (scheduled.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('예정된 경기가 없습니다. 위 버튼을 눌러 경기를 등록해 보세요.'),
          )
        else
          ...scheduled.map((m) {
            final dDay = _calcDDay(m['matchDate']?.toString());
            return _matchTile(
              m['title'] ?? '',
              '${m['matchDate']} · ${m['matchType']} · ${m['locationName']}',
              Icons.event,
              () => _openMatchDetailSheet(m),
              badgeText: dDay,
              highlightBadge: dDay == '오늘' || dDay == 'D-1',
            );
          }),
        _sectionTitle('완료된 경기 (${completed.length})'),
        if (completed.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('완료된 경기가 아직 없습니다.'),
          )
        else
          ...completed.map(
            (m) => _matchTile(
              '${m['title']}  (${m['myScore']} : ${m['opponentScore']})',
              '${m['matchDate']} · ${m['matchType']} · ${m['locationName']}',
              Icons.check_circle_outline,
              () => _openMatchDetailSheet(m),
            ),
          ),
      ],
    );
  }
}
