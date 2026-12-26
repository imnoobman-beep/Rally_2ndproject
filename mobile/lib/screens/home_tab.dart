import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';
import '../services/club_api.dart';
import '../services/guest_group_api.dart';
import '../services/recruitment_api.dart';
import '../widgets/home_news.dart';
import '../widgets/home_videos.dart';
import '../widgets/practice_training_panel.dart';
import 'club_detail.dart';
import 'group_widgets.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    this.guest = false,
    required this.active,
    required this.onCalendar,
    required this.onOpenGroups,
  });

  final bool guest;
  final bool active;
  final VoidCallback onCalendar;
  final VoidCallback onOpenGroups;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _feedKey = GlobalKey();
  late final RecruitmentApi _groups = widget.guest
      ? const GuestGroupApi()
      : const RecruitmentApi();
  Future<List<Club>>? _clubs;
  bool _showClubs = false;

  void _reloadClubs() {
    _clubs = ClubApi(_groups.transport).search()..ignore();
  }

  void _selectFeed(bool clubs) => setState(() {
    _showClubs = clubs;
    if (clubs && _clubs == null) _reloadClubs();
  });

  void _jumpToClubs() {
    _selectFeed(true);
    final target = _feedKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _openClub(Club club) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ClubDetailScreen(id: club.id, recruitmentApi: _groups),
      ),
    );
    if (mounted) setState(_reloadClubs);
  }

  Widget _clubFeed() => GroupLoad<List<Club>>(
    future: _clubs!,
    retry: () => setState(_reloadClubs),
    builder: (clubs) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (clubs.isEmpty) const GroupEmpty('표시할 동호회가 없습니다.'),
        for (final club in clubs)
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.groups_outlined,
                color: RallyDesign.green,
              ),
              title: Text(club.name),
              subtitle: Text('${club.region} · ${club.venue}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openClub(club),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: widget.onOpenGroups,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('모임 페이지 열기'),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('배드민턴 홈', style: text.titleLarge)),
            IconButton.filledTonal(
              tooltip: '홈 달력 열기',
              onPressed: widget.onCalendar,
              style: IconButton.styleFrom(
                backgroundColor: RallyDesign.raised,
                foregroundColor: RallyDesign.lime,
              ),
              icon: const Icon(Icons.calendar_month_outlined),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text('추천 영상', style: text.titleMedium),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => openPracticeWarmup(context),
                  child: const Text('체조'),
                ),
                OutlinedButton(
                  onPressed: _jumpToClubs,
                  child: const Text('모임'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        HomeVideos(active: widget.active),
        const SizedBox(height: 24),
        Wrap(
          key: _feedKey,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(_showClubs ? '동호회 목록' : '최근 소식', style: text.titleMedium),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: RallyDesign.lime,
                selectedForegroundColor: RallyDesign.ink,
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('뉴스')),
                ButtonSegment(value: true, label: Text('동호회')),
              ],
              selected: {_showClubs},
              onSelectionChanged: (values) => _selectFeed(values.first),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Offstage(offstage: _showClubs, child: const HomeNews(compact: true)),
        if (_showClubs) _clubFeed(),
        const SizedBox(height: 76),
      ],
    );
  }
}
