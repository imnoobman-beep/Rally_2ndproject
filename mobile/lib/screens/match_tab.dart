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

  Widget _matchTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Card(
      color: widget.sandColor,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: widget.forestColor),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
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

  void _openCreateMatchSheet() {
    final forest = widget.forestColor;
    final titleCtrl = TextEditingController();
    final placeQueryCtrl = TextEditingController();

    String matchType = '복식';
    DateTime selectedDate = DateTime.now();
    TimeOfDay selectedTime = const TimeOfDay(hour: 19, minute: 0);

    List<dynamic> placeResults = [];
    bool searchingPlace = false;
    String selectedPlaceName = '';
    String selectedPlaceAddress = '';
    double? selectedLat;
    double? selectedLng;

    String formatDateTime() {
      final y = selectedDate.year;
      final m = selectedDate.month.toString().padLeft(2, '0');
      final d = selectedDate.day.toString().padLeft(2, '0');
      final hh = selectedTime.hour.toString().padLeft(2, '0');
      final mm = selectedTime.minute.toString().padLeft(2, '0');
      return '$y-$m-$d $hh:$mm';
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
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
                    '새 경기 등록',
                    style: Theme.of(ctx).textTheme.headlineSmall
                        ?.copyWith(color: forest, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: '경기 제목',
                      hintText: '예: 토요 복식 연습',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text(
                        '경기 유형',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 12),
                      ChoiceChip(
                        label: const Text('단식'),
                        selected: matchType == '단식',
                        onSelected: (_) =>
                            setSheetState(() => matchType = '단식'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('복식'),
                        selected: matchType == '복식',
                        onSelected: (_) =>
                            setSheetState(() => matchType = '복식'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final pickedDate = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (pickedDate == null || !ctx.mounted) return;
                      final pickedTime = await showTimePicker(
                        context: ctx,
                        initialTime: selectedTime,
                      );
                      setSheetState(() {
                        selectedDate = pickedDate;
                        if (pickedTime != null) selectedTime = pickedTime;
                      });
                    },
                    icon: const Icon(Icons.calendar_today),
                    label: Text('일시: ${formatDateTime()}'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: placeQueryCtrl,
                          decoration: const InputDecoration(
                            labelText: '체육관 / 장소 검색',
                            hintText: '예: 배드민턴장, 강남구민체육관',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (val) async {
                            setSheetState(() => searchingPlace = true);
                            final res = await MatchApi.searchPlaces(val);
                            setSheetState(() {
                              placeResults = res;
                              searchingPlace = false;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          setSheetState(() => searchingPlace = true);
                          final res = await MatchApi.searchPlaces(
                            placeQueryCtrl.text,
                          );
                          setSheetState(() {
                            placeResults = res;
                            searchingPlace = false;
                          });
                        },
                        child: const Text('검색'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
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
                      color: const Color(0x55d5f347),
                      elevation: 0,
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.place, color: forest),
                        title: Text(
                          selectedPlaceName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(selectedPlaceAddress),
                      ),
                    ),
                  if (placeResults.isNotEmpty)
                    Container(
                      constraints: const BoxConstraints(maxHeight: 180),
                      decoration: BoxDecoration(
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
                            content: Text('경기 제목을 입력하고 장소를 검색해서 선택해 주세요.'),
                          ),
                        );
                        return;
                      }
                      final ok = await MatchApi.createMatch({
                        'title': titleCtrl.text.trim(),
                        'matchDate': formatDateTime(),
                        'matchType': matchType,
                        'locationName': selectedPlaceName,
                        'locationAddress': selectedPlaceAddress,
                        'latitude': selectedLat,
                        'longitude': selectedLng,
                      });
                      if (ok && ctx.mounted) {
                        Navigator.pop(ctx);
                        await loadMatches();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('경기가 등록되었습니다!')),
                          );
                        }
                      }
                    },
                    child: const Text('경기 등록하기'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 28,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                match['title'] ?? '',
                style: Theme.of(ctx).textTheme.headlineSmall
                    ?.copyWith(color: forest, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text('일시: ${match['matchDate'] ?? ''}'),
              Text('유형: ${match['matchType'] ?? ''}'),
              Text('장소: ${match['locationName'] ?? ''}'),
              if ((match['locationAddress'] ?? '').toString().isNotEmpty)
                Text('주소: ${match['locationAddress']}'),
              const SizedBox(height: 16),
              if (isCompleted)
                Card(
                  color: widget.sandColor,
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      '최종 스코어:  나 ${match['myScore']}  :  ${match['opponentScore']} 상대',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: forest,
                      ),
                    ),
                  ),
                )
              else ...[
                const Text(
                  '경기 결과(스코어) 기록하기',
                  style: TextStyle(fontWeight: FontWeight.w700),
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
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(':', style: TextStyle(fontSize: 20)),
                    ),
                    Expanded(
                      child: TextField(
                        controller: oppScoreCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '상대 점수',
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
                  ),
                  onPressed: () async {
                    final my = int.tryParse(myScoreCtrl.text) ?? 0;
                    final opp = int.tryParse(oppScoreCtrl.text) ?? 0;
                    final ok = await MatchApi.finishMatch(match['id'], my, opp);
                    if (ok && ctx.mounted) {
                      Navigator.pop(ctx);
                      await loadMatches();
                    }
                  },
                  child: const Text('스코어 저장하고 완료 처리'),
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
          onPressed: _openCreateMatchSheet,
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
          ...scheduled.map(
            (m) => _matchTile(
              m['title'] ?? '',
              '${m['matchDate']} · ${m['matchType']} · ${m['locationName']}',
              Icons.event,
              () => _openMatchDetailSheet(m),
            ),
          ),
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
