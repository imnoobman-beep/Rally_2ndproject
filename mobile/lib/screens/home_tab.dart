import 'package:material_ui/material_ui.dart';

import '../design/rally_theme.dart';

import '../services/auth_service.dart';
import '../services/rally_calendar.dart';
import '../widgets/home_calendar.dart';
import '../widgets/home_news.dart';

class HomeTab extends StatefulWidget {
  final bool guest;
  final RallyCalendar? calendar;
  const HomeTab({super.key, this.guest = false, this.calendar});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  int index = 0;
  late final RallyCalendar _calendar =
      widget.calendar ??
      RallyCalendar(guest: widget.guest, memberId: AuthService.currentId);

  @override
  void dispose() {
    if (widget.calendar == null) _calendar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          for (final (i, name) in ['소식', '영상', '달력'].indexed)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => index = i),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: index == i ? RallyDesign.lime : RallyDesign.stroke,
                        width: index == i ? 3 : 1,
                      ),
                    ),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: index == i ? RallyDesign.lime : RallyDesign.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 20),
      if (index == 2)
        RallyCalendarPanel(calendar: _calendar)
      else if (index == 0) ...[
        const RallyArtwork(asset: RallyDesign.court, height: 206),
        const SizedBox(height: 14),
        const HomeNews(),
      ],
      const SizedBox(height: 76),
    ],
  );
}
