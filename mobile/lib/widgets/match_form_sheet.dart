import '../theme/app_text.dart';

import '../design/rally_theme.dart';

import 'package:material_ui/material_ui.dart';

import '../services/match_api.dart';
import '../services/rally_calendar.dart';
import 'calendar_prompt.dart';
import 'map_search_dialog.dart';

/// 모임에서 경기를 등록할 때 미리 채우는 값과, 경기 목록 대신 모임에 저장하는 방법.
class MatchFormPreset {
  const MatchFormPreset({
    required this.title,
    required this.start,
    this.end,
    required this.placeName,
    this.placeAddress = '',
    this.venueType = '',
    this.latitude,
    this.longitude,
    required this.people,
    required this.save,
  });

  final String title, placeName, placeAddress, venueType;
  final DateTime start;
  final DateTime? end;
  final double? latitude, longitude;

  /// 나를 뺀 확정 참가자. key로 고르고 label로 보여 줍니다.
  final List<({String key, String label})> people;

  /// 성공하면 null, 실패하면 보여 줄 안내 문구.
  final Future<String?> Function(
    Map<String, dynamic> match,
    List<String> players,
  )
  save;
}

class MatchFormSheet extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final Color sandColor;
  final String userId;
  final String initialVenueFilter;
  final VoidCallback onSaved;
  final RallyCalendar? calendar;
  final MatchFormPreset? preset;

  const MatchFormSheet({
    super.key,
    required this.forestColor,
    required this.limeColor,
    required this.sandColor,
    required this.userId,
    required this.initialVenueFilter,
    required this.onSaved,
    this.calendar,
    this.preset,
  });

  @override
  State<MatchFormSheet> createState() => _MatchFormSheetState();
}

class _MatchFormSheetState extends State<MatchFormSheet> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _placeQueryCtrl = TextEditingController();
  final GlobalKey _titleKey = GlobalKey();
  final GlobalKey _placeKey = GlobalKey();

  String _matchType = '복식';
  late String _searchType; // 검색할 때만 쓰는 시설 종류
  String _selectedVenueType = '체육관'; // 고른 장소의 시설 종류
  late DateTime _selectedDate;
  TimeOfDay _selectedTime = const TimeOfDay(hour: 19, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 21, minute: 0);

  List<dynamic> _placeResults = [];
  int _request = 0;
  bool _searchingPlace = false;
  bool _searched = false;
  bool _saving = false;
  bool _checked = false; // 등록을 한 번 누른 뒤부터 빈 칸을 빨갛게 표시
  String? _error;
  String _selectedPlaceName = '';
  String _selectedPlaceAddress = '';
  double? _selectedLat;
  double? _selectedLng;
  final Set<String> _players = {};

  int get _maxPlayers => _matchType == '단식' ? 1 : 3;

  @override
  void initState() {
    super.initState();
    _searchType = widget.initialVenueFilter;
    // 기본 시작 시간(19시)이 지났으면 내일로 잡아 바로 '완료'가 되지 않게 합니다.
    final now = DateTime.now();
    _selectedDate = DateTime(
      now.year,
      now.month,
      now.day + (now.hour >= 19 ? 1 : 0),
    );
    if (widget.preset case final preset?) _applyPreset(preset);
  }

  void _applyPreset(MatchFormPreset preset) {
    final start = preset.start;
    final lastMinute = DateTime(start.year, start.month, start.day, 23, 59);
    var end = preset.end ?? start.add(const Duration(hours: 2));
    if (end.isAfter(lastMinute)) end = lastMinute;
    _titleCtrl.text = preset.title;
    _selectedDate = DateTime(start.year, start.month, start.day);
    _selectedTime = TimeOfDay.fromDateTime(start);
    _endTime = TimeOfDay.fromDateTime(end);
    _selectedPlaceName = preset.placeName;
    _selectedPlaceAddress = preset.placeAddress;
    if (preset.venueType.isNotEmpty) _selectedVenueType = preset.venueType;
    _selectedLat = preset.latitude;
    _selectedLng = preset.longitude;
    _placeQueryCtrl.text = preset.placeName;
    if (preset.people.length == 1) _players.add(preset.people.single.key);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _placeQueryCtrl.dispose();
    super.dispose();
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

  String _formatOnlyDate() {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final y = _selectedDate.year;
    final m = _selectedDate.month.toString().padLeft(2, '0');
    final d = _selectedDate.day.toString().padLeft(2, '0');
    final w = weekdays[_selectedDate.weekday - 1];
    return '$y-$m-$d ($w)';
  }

  String _formatTime(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatDateTime() {
    final y = _selectedDate.year;
    final m = _selectedDate.month.toString().padLeft(2, '0');
    final d = _selectedDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d ${_formatTime(_selectedTime)} ~ ${_formatTime(_endTime)}';
  }

  Future<void> _pickDateAndTimes() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: '1단계 · 경기 날짜 선택',
      confirmText: '다음',
      cancelText: '취소',
    );
    if (pickedDate == null || !mounted) return;
    setState(() => _selectedDate = pickedDate);

    final pickedStart = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      helpText: '2단계 · 시작 시간 선택',
      confirmText: '다음',
      cancelText: '취소',
    );
    if (pickedStart == null || !mounted) return;
    final autoEnd = TimeOfDay(
      hour: (pickedStart.hour + 2) % 24,
      minute: pickedStart.minute,
    );
    setState(() {
      _selectedTime = pickedStart;
      _endTime = autoEnd;
    });

    final pickedEnd = await showTimePicker(
      context: context,
      initialTime: autoEnd,
      helpText: '3단계 · 종료 시간 선택',
      confirmText: '확인',
      cancelText: '유지',
    );
    if (pickedEnd != null && mounted) {
      setState(() => _endTime = pickedEnd);
    }
  }

  Future<void> _pickStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      helpText: '시작 시간 선택',
      confirmText: '다음',
      cancelText: '취소',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedTime = picked;
      _endTime = TimeOfDay(hour: (picked.hour + 2) % 24, minute: picked.minute);
    });
    await _pickEnd();
  }

  Future<void> _pickEnd() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
      helpText: '종료 시간 선택',
      confirmText: '확인',
      cancelText: '취소',
    );
    if (picked != null && mounted) setState(() => _endTime = picked);
  }

  void _choosePlace(
    String name,
    String address,
    String type,
    Object? lat,
    Object? lng,
  ) {
    setState(() {
      _request++;
      _searchingPlace = false;
      _searched = false;
      _selectedPlaceName = name;
      _selectedPlaceAddress = address;
      _selectedVenueType = type;
      _selectedLat = double.tryParse('${lat ?? ''}');
      _selectedLng = double.tryParse('${lng ?? ''}');
      _placeQueryCtrl.text = name;
      _placeResults = [];
      _error = null;
    });
  }

  Future<void> _pickOnMap() async {
    final picked = await showDialog(
      context: context,
      builder: (_) => MapSearchDialog(
        forestColor: widget.forestColor,
        limeColor: widget.limeColor,
        initialVenueType: _searchType,
      ),
    );
    if (picked == null || !mounted) return;
    final name = (picked['name'] ?? '').toString();
    final address = (picked['address'] ?? '').toString();
    _choosePlace(
      name,
      address,
      (picked['venueType'] ?? _classifyVenueType(name, address)).toString(),
      picked['lat'],
      picked['lng'],
    );
  }

  Future<void> _searchPlaceByKeyword(String input) async {
    final kw = input.trim();
    final request = ++_request;
    setState(() => _searchingPlace = true);
    final res = await MatchApi.searchPlaces(kw, venueType: _searchType);
    if (mounted && request == _request) {
      setState(() {
        _placeResults = res;
        _searchingPlace = false;
        _searched = true;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final noTitle = _titleCtrl.text.trim().isEmpty;
    final noPlace = _selectedPlaceName.isEmpty;
    if (noTitle || noPlace) {
      // 스낵바는 이 창 뒤에 가려지므로 안내를 창 안에 보여 줍니다.
      setState(() {
        _checked = true;
        _error = noTitle && noPlace
            ? '경기 제목을 입력하고 장소를 골라 주세요.'
            : noTitle
            ? '경기 제목을 입력해 주세요.'
            : '장소를 검색한 뒤 목록에서 골라 주세요.';
      });
      final target = (noTitle ? _titleKey : _placeKey).currentContext;
      if (target != null) {
        await Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 250),
        );
      }
      return;
    }
    final payload = <String, dynamic>{
      'title': _titleCtrl.text.trim(),
      'matchDate': _formatDateTime(),
      'endTime': _formatTime(_endTime),
      'matchType': _matchType,
      'venueType': _selectedVenueType,
      'locationName': _selectedPlaceName,
      'locationAddress': _selectedPlaceAddress,
      'latitude': _selectedLat,
      'longitude': _selectedLng,
      'hostId': widget.userId,
    };

    if (widget.preset case final preset?) return _savePreset(preset, payload);

    final calendar = widget.calendar;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final add = calendar == null ? false : await askToAddToCalendar(context);
      if (!mounted) return;
      if (add == null) {
        setState(() => _error = '아직 등록되지 않았어요. 다시 눌러 예/아니오를 골라 주세요.');
        return;
      }
      final result = await MatchApi.createMatch(
        payload,
        resolveCalendarId: add,
      );
      if (!result.ok) {
        if (mounted) {
          setState(() => _error = '경기를 등록하지 못했어요. 서버 연결을 확인하고 다시 시도해 주세요.');
        }
        return;
      }

      var message = '경기가 등록되었습니다.';
      if (add) {
        try {
          final id = result.id;
          if (id == null) throw StateError('Missing match ID');
          await calendar.addMatch(id, payload, CalendarKind.hosted);
          message = '경기와 달력 일정을 등록했습니다.';
        } catch (_) {
          message = '경기는 등록됐어요. 경기 상세에서 달력 추가를 다시 시도해 주세요.';
        }
      }
      if (!mounted) return;
      _notice(message);
      Navigator.pop(context);
      widget.onSaved();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _savePreset(
    MatchFormPreset preset,
    Map<String, dynamic> payload,
  ) async {
    if (_players.isEmpty) {
      setState(() => _error = '함께 경기할 참가자를 골라 주세요.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await preset.save(payload, _players.toList());
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error != null) return;
    _notice('경기가 모임에 등록되었습니다.');
    Navigator.pop(context);
    widget.onSaved();
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_saving, child: _buildForm(context));

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: AppText.family,
        fontSize: AppText.itemSize,
        fontWeight: AppText.itemWeight,
        color: RallyDesign.green,
      ),
    ),
  );

  Widget _timeButton(IconData icon, String text, VoidCallback onPressed) =>
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: RallyDesign.text,
          backgroundColor: RallyDesign.raised,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          side: BorderSide(color: RallyDesign.green.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(
          text,
          style: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.itemSize,
            fontWeight: AppText.itemWeight,
          ),
        ),
      );

  InputDecoration _input(String hint, {String? error}) => InputDecoration(
    hintText: hint,
    errorText: error,
    filled: true,
    fillColor: RallyDesign.surface,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  );

  Widget _buildForm(BuildContext context) {
    final media = MediaQuery.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '새 경기 등록',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontFamily: AppText.family,
                          fontSize: AppText.titleSize,
                          fontWeight: AppText.titleWeight,
                          color: RallyDesign.green,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '닫기',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _fields(),
                  ),
                ),
              ),
              _submitBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _submitBar() => Container(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
    decoration: const BoxDecoration(
      color: RallyDesign.surface,
      border: Border(top: BorderSide(color: RallyDesign.stroke)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.itemSize,
                  fontWeight: AppText.itemWeight,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: RallyDesign.lime,
            foregroundColor: RallyDesign.ink,
            minimumSize: const Size(0, 52),
          ),
          onPressed: _saving ? null : _save,
          child: Text(
            _saving ? '등록 중…' : '경기 등록하기',
            style: const TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.itemSize,
              fontWeight: AppText.itemWeight,
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _fields() {
    final forest = widget.forestColor;
    final placeMissing = _checked && _selectedPlaceName.isEmpty;
    return [
      KeyedSubtree(key: _titleKey, child: _label('경기 제목')),
      TextField(
        controller: _titleCtrl,
        textInputAction: TextInputAction.done,
        onChanged: (_) {
          if (_checked) setState(() => _error = null);
        },
        decoration: _input(
          '예: 토요 복식 연습',
          error: _checked && _titleCtrl.text.trim().isEmpty
              ? '제목을 입력해 주세요.'
              : null,
        ),
      ),
      _label('경기 유형'),
      SegmentedButton<String>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(0, 46),
          backgroundColor: RallyDesign.raised,
          foregroundColor: RallyDesign.green,
          selectedBackgroundColor: widget.limeColor,
          selectedForegroundColor: forest,
          textStyle: const TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.itemSize,
            fontWeight: AppText.itemWeight,
          ),
        ),
        segments: const [
          ButtonSegment(value: '단식', label: Text('단식')),
          ButtonSegment(value: '복식', label: Text('복식')),
        ],
        selected: {_matchType},
        onSelectionChanged: (next) => setState(() {
          _matchType = next.first;
          if (_players.length > _maxPlayers) _players.clear();
        }),
      ),
      if (widget.preset case final preset?) ...[
        _label('함께 경기할 참가자 (${_players.length}/$_maxPlayers)'),
        Wrap(
          spacing: 6,
          children: [
            for (final person in preset.people)
              FilterChip(
                label: Text(person.label),
                selected: _players.contains(person.key),
                selectedColor: widget.limeColor,
                onSelected:
                    !_players.contains(person.key) &&
                        _players.length >= _maxPlayers
                    ? null
                    : (chosen) => setState(() {
                        chosen
                            ? _players.add(person.key)
                            : _players.remove(person.key);
                        _error = null;
                      }),
              ),
          ],
        ),
      ],
      _label('날짜와 시간'),
      _timeButton(Icons.calendar_today, _formatOnlyDate(), _pickDateAndTimes),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _timeButton(
              Icons.play_arrow_rounded,
              '시작 ${_formatTime(_selectedTime)}',
              _pickStart,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _timeButton(
              Icons.stop_rounded,
              '종료 ${_formatTime(_endTime)}',
              _pickEnd,
            ),
          ),
        ],
      ),
      KeyedSubtree(key: _placeKey, child: _label('장소')),
      if (_selectedPlaceName.isNotEmpty) ...[
        Material(
          color: widget.sandColor,
          borderRadius: BorderRadius.circular(12),
          child: ListTile(
            leading: Icon(Icons.check_circle, color: RallyDesign.green),
            title: Text(
              '$_selectedPlaceName [$_selectedVenueType]',
              style: TextStyle(
                fontFamily: AppText.family,
                fontSize: AppText.itemSize,
                fontWeight: AppText.itemWeight,
                color: RallyDesign.green,
              ),
            ),
            subtitle: Text(_selectedPlaceAddress),
          ),
        ),
        const SizedBox(height: 10),
      ],
      Wrap(
        spacing: 6,
        children: [
          for (final type in ['전체', '체육관', '학교', '운동장', '기타'])
            ChoiceChip(
              label: Text(type),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              selected: _searchType == type,
              selectedColor: widget.limeColor,
              labelStyle: TextStyle(
                color: _searchType == type ? RallyDesign.ink : RallyDesign.text,
              ),
              onSelected: (_) {
                setState(() {
                  _searchType = type;
                  _placeResults = [];
                });
                final text = _placeQueryCtrl.text;
                _searchPlaceByKeyword(text == _selectedPlaceName ? '' : text);
              },
            ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _placeQueryCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: _searchPlaceByKeyword,
              decoration: _input(
                '지역이나 시설 이름',
                error: placeMissing ? '검색한 뒤 목록에서 골라 주세요.' : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: RallyDesign.lime,
              foregroundColor: RallyDesign.ink,
              minimumSize: const Size(64, 52),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => _searchPlaceByKeyword(_placeQueryCtrl.text),
            child: const Text('검색'),
          ),
        ],
      ),
      if (_searchingPlace)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_placeResults.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.only(top: 10, bottom: 6),
          child: Text(
            '아래에서 장소를 눌러 골라 주세요.',
            style: TextStyle(
              fontFamily: AppText.family,
              fontSize: AppText.detailSize,
              fontWeight: AppText.detailWeight,
            ),
          ),
        ),
        Material(
          color: RallyDesign.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: RallyDesign.stroke),
          ),
          child: Column(
            children: [
              for (final (i, p) in _placeResults.take(5).indexed) ...[
                if (i > 0) const Divider(height: 1),
                _placeTile(p),
              ],
            ],
          ),
        ),
      ] else if (_searched)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('검색된 시설이 없어요. 다른 이름으로 찾거나 지도에서 골라 주세요.'),
        ),
      TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: RallyDesign.green,
          minimumSize: const Size(0, 48),
        ),
        onPressed: _pickOnMap,
        icon: const Icon(Icons.map_outlined),
        label: const Text('지도에서 시설 찾기'),
      ),
    ];
  }

  Widget _placeTile(dynamic place) {
    final name = (place['place_name'] ?? '').toString();
    final address = (place['address_name'] ?? '').toString();
    final type =
        (place['venue_type'] ??
                _classifyVenueType(
                  name,
                  (place['category_name'] ?? '').toString(),
                ))
            .toString();
    return ListTile(
      dense: true,
      title: Text('$name ($type)'),
      subtitle: Text(address),
      onTap: () => _choosePlace(name, address, type, place['y'], place['x']),
    );
  }
}
