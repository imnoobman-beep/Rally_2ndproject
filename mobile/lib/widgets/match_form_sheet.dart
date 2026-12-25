import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';

import '../services/match_api.dart';
import '../services/rally_calendar.dart';
import 'calendar_prompt.dart';
import 'map_search_dialog.dart';

class MatchFormSheet extends StatefulWidget {
  final Color forestColor;
  final Color limeColor;
  final Color sandColor;
  final String userId;
  final String initialVenueFilter;
  final VoidCallback onSaved;
  final RallyCalendar? calendar;

  const MatchFormSheet({
    super.key,
    required this.forestColor,
    required this.limeColor,
    required this.sandColor,
    required this.userId,
    required this.initialVenueFilter,
    required this.onSaved,
    this.calendar,
  });

  @override
  State<MatchFormSheet> createState() => _MatchFormSheetState();
}

class _MatchFormSheetState extends State<MatchFormSheet> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _placeQueryCtrl = TextEditingController();

  String _matchType = '복식';
  late String _selectedVenueType;
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = const TimeOfDay(hour: 19, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 21, minute: 0);

  List<dynamic> _placeResults = [];
  int _request = 0;
  bool _searchingPlace = false;
  bool _saving = false;
  String _selectedPlaceName = '';
  String _selectedPlaceAddress = '';
  double? _selectedLat;
  double? _selectedLng;

  @override
  void initState() {
    super.initState();
    _selectedVenueType = widget.initialVenueFilter;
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
      confirmText: 'NEXT',
      cancelText: '취소',
    );
    if (pickedDate == null || !mounted) return;
    setState(() => _selectedDate = pickedDate);

    final pickedStart = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      helpText: '2단계 · 시작 시간 선택',
      confirmText: 'NEXT',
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
      confirmText: 'DONE',
      cancelText: '유지',
    );
    if (pickedEnd != null && mounted) {
      setState(() => _endTime = pickedEnd);
    }
  }

  Future<void> _searchPlaceByKeyword(String input) async {
    final kw = input.trim();
    final request = ++_request;
    setState(() => _searchingPlace = true);
    final res = await MatchApi.searchPlaces(kw, venueType: _selectedVenueType);
    if (mounted && request == _request) {
      setState(() {
        _placeResults = res;
        _searchingPlace = false;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_titleCtrl.text.trim().isEmpty || _selectedPlaceName.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('경기 제목을 입력하고 장소를 선택해 주세요.')));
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

    final calendar = widget.calendar;
    setState(() => _saving = true);
    try {
      final add = calendar == null ? false : await askToAddToCalendar(context);
      if (!mounted || add == null) return;
      final result = await MatchApi.createMatch(
        payload,
        resolveCalendarId: add,
      );
      if (!result.ok) {
        if (mounted) _notice('경기를 등록하지 못했어요. 다시 시도해 주세요.');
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

  void _notice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) =>
      PopScope(canPop: !_saving, child: _buildForm(context));

  Widget _buildForm(BuildContext context) {
    final forest = widget.forestColor;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '새 경기 등록',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: RallyDesign.green,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: '경기 제목',
                  hintText: '예: 토요 복식 연습',
                  filled: true,
                  fillColor: RallyDesign.surface,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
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
                        color: RallyDesign.green,
                      ),
                    ),
                    const Spacer(),
                    ChoiceChip(
                      label: const Text('단식'),
                      selected: _matchType == '단식',
                      labelStyle: TextStyle(
                        color: _matchType == '단식'
                            ? RallyDesign.ink
                            : RallyDesign.text,
                      ),
                      showCheckmark: false,
                      selectedColor: widget.limeColor,
                      onSelected: (_) => setState(() => _matchType = '단식'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('복식'),
                      selected: _matchType == '복식',
                      labelStyle: TextStyle(
                        color: _matchType == '복식'
                            ? RallyDesign.ink
                            : RallyDesign.text,
                      ),
                      showCheckmark: false,
                      selectedColor: widget.limeColor,
                      onSelected: (_) => setState(() => _matchType = '복식'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: widget.sandColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '시설 필터',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: RallyDesign.green,
                      ),
                    ),
                    for (final vType in ['전체', '체육관', '학교', '운동장', '기타'])
                      ChoiceChip(
                        label: Text(vType),
                        selected: _selectedVenueType == vType,
                        labelStyle: TextStyle(
                          color: _selectedVenueType == vType
                              ? RallyDesign.ink
                              : RallyDesign.text,
                        ),
                        showCheckmark: false,
                        selectedColor: widget.limeColor,
                        onSelected: (_) {
                          setState(() {
                            if (_placeQueryCtrl.text == _selectedPlaceName) {
                              _placeQueryCtrl.clear();
                            }
                            _selectedVenueType = vType;
                            _selectedPlaceName = '';
                            _placeResults = [];
                          });
                          _searchPlaceByKeyword(_placeQueryCtrl.text);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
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
                        foregroundColor: RallyDesign.text,
                        backgroundColor: RallyDesign.raised,
                        side: BorderSide(color: forest),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: _pickDateAndTimes,
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text(
                        '날짜: ${_formatOnlyDate()}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: RallyDesign.text,
                              backgroundColor: RallyDesign.raised,
                              side: BorderSide(
                                color: forest.withValues(alpha: 0.4),
                              ),
                            ),
                            onPressed: () async {
                              final pickedStart = await showTimePicker(
                                context: context,
                                initialTime: _selectedTime,
                                helpText: '시작 시간 선택',
                                confirmText: 'NEXT',
                              );
                              if (pickedStart == null || !context.mounted) {
                                return;
                              }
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
                                helpText: '종료 시간 선택',
                                confirmText: 'DONE',
                              );
                              if (pickedEnd != null && mounted) {
                                setState(() => _endTime = pickedEnd);
                              }
                            },
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 18,
                            ),
                            label: Text('시작 ${_formatTime(_selectedTime)}'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: RallyDesign.text,
                              backgroundColor: RallyDesign.raised,
                              side: BorderSide(
                                color: forest.withValues(alpha: 0.4),
                              ),
                            ),
                            onPressed: () async {
                              final pickedEnd = await showTimePicker(
                                context: context,
                                initialTime: _endTime,
                                helpText: '종료 시간 선택',
                                confirmText: 'DONE',
                              );
                              if (pickedEnd != null && mounted) {
                                setState(() => _endTime = pickedEnd);
                              }
                            },
                            icon: const Icon(Icons.stop_rounded, size: 18),
                            label: Text('종료 ${_formatTime(_endTime)}'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _placeQueryCtrl,
                      decoration: const InputDecoration(
                        labelText: '체육관 / 학교 / 운동장 검색',
                        hintText: '예: 수원, 강남, 화성',
                        filled: true,
                        fillColor: RallyDesign.surface,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: _searchPlaceByKeyword,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: RallyDesign.lime,
                      foregroundColor: RallyDesign.ink,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                    ),
                    onPressed: () =>
                        _searchPlaceByKeyword(_placeQueryCtrl.text),
                    child: const Text('검색'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: RallyDesign.text,
                  backgroundColor: RallyDesign.raised,
                  side: BorderSide(color: forest),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () async {
                  final picked = await showDialog(
                    context: context,
                    builder: (_) => MapSearchDialog(
                      forestColor: widget.forestColor,
                      limeColor: widget.limeColor,
                      initialVenueType: _selectedVenueType,
                    ),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _request++;
                      _searchingPlace = false;
                      _selectedPlaceName = (picked['name'] ?? '').toString();
                      _selectedPlaceAddress = (picked['address'] ?? '')
                          .toString();
                      _selectedVenueType =
                          (picked['venueType'] ??
                                  _classifyVenueType(
                                    _selectedPlaceName,
                                    _selectedPlaceAddress,
                                  ))
                              .toString();
                      _selectedLat = double.tryParse('${picked['lat'] ?? ''}');
                      _selectedLng = double.tryParse('${picked['lng'] ?? ''}');
                      _placeQueryCtrl.text = _selectedPlaceName;
                      _placeResults = [];
                    });
                  }
                },
                icon: const Icon(Icons.map_outlined),
                label: const Text('지도에서 시설 찾기'),
              ),
              const SizedBox(height: 8),
              if (_searchingPlace)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_selectedPlaceName.isNotEmpty)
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
                      '$_selectedPlaceName [$_selectedVenueType]',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: RallyDesign.green,
                      ),
                    ),
                    subtitle: Text(_selectedPlaceAddress),
                  ),
                ),
              if (_placeResults.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: Material(
                    color: RallyDesign.surface,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: RallyDesign.stroke),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _placeResults.length > 5
                          ? 5
                          : _placeResults.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = _placeResults[i];
                        final name = (p['place_name'] ?? '').toString();
                        final cat = (p['category_name'] ?? '').toString();
                        final vType =
                            (p['venue_type'] ?? _classifyVenueType(name, cat))
                                .toString();
                        final addr = (p['address_name'] ?? '').toString();
                        return ListTile(
                          dense: true,
                          title: Text('$name ($vType)'),
                          subtitle: Text(addr),
                          onTap: () {
                            setState(() {
                              _selectedPlaceName = name;
                              _selectedPlaceAddress = addr;
                              _selectedVenueType = vType;
                              _selectedLat = double.tryParse('${p['y'] ?? ''}');
                              _selectedLng = double.tryParse('${p['x'] ?? ''}');
                              _placeQueryCtrl.text = name;
                              _placeResults = [];
                            });
                          },
                        );
                      },
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: RallyDesign.lime,
                  foregroundColor: RallyDesign.ink,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? '등록 중…' : '경기 등록하기'),
              ),
              TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('닫기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
