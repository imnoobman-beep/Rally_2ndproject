import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/guest_group_api.dart';
import '../services/rally_calendar.dart';
import '../services/recruitment_api.dart';
import '../theme.dart';
import '../widgets/home_news.dart';
import '../widgets/home_next_match.dart';
import '../widgets/home_recruitments.dart';
import '../widgets/home_week.dart';
import 'group_partner_screen.dart';
import 'shuttle_draw.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    this.guest = false,
    this.active = true,
    this.calendar,
    this.recruitments,
    this.onOpenTab,
    this.onOpenCalendar,
  });

  final bool guest, active;
  final RallyCalendar? calendar;
  final RecruitmentApi? recruitments;

  /// 하단 메뉴의 순서와 같은 번호로 다른 탭을 엽니다.
  final ValueChanged<int>? onOpenTab;
  final VoidCallback? onOpenCalendar;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  late final RallyCalendar _calendar =
      widget.calendar ??
      RallyCalendar(guest: widget.guest, memberId: AuthService.currentId);
  late final RecruitmentApi _recruitments =
      widget.recruitments ??
      (widget.guest ? const GuestGroupApi() : const RecruitmentApi());

  @override
  void dispose() {
    if (widget.calendar == null) _calendar.dispose();
    super.dispose();
  }

  void _tab(int index) => widget.onOpenTab?.call(index);

  void _push(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HomeNextMatch(
        calendar: _calendar,
        guest: widget.guest,
        memberId: AuthService.currentId,
        active: widget.active,
        onOpenMatches: () => _tab(1),
        onFindPeople: () => _tab(3),
      ),
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (icon, label, open) in [
                (
                  Icons.person_search_outlined,
                  '파트너',
                  () => _push(GroupPartnerScreen(api: _recruitments)),
                ),
                (Icons.add, '경기 등록', () => _tab(1)),
                (Icons.shuffle, '팀 뽑기', () => _push(const ShuttleDraw())),
                (Icons.play_circle_outline, '영상 분석', () => _tab(2)),
              ])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: open,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: RallyColors.ground,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Icon(icon, size: 23),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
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
      ),
      const SizedBox(height: 12),
      HomeRecruitments(
        api: _recruitments,
        active: widget.active,
        onSeeAll: () => _tab(3),
      ),
      const SizedBox(height: 12),
      HomeWeek(calendar: _calendar, onOpenCalendar: widget.onOpenCalendar),
      const SizedBox(height: 24),
      const HomeNews(),
      const SizedBox(height: 76),
    ],
  );
}
