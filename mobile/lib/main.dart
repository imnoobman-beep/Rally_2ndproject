import 'services/guest_group_api.dart';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/analysis_tab.dart';

import 'screens/group_tab.dart';
import 'screens/match_tab.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/admin_member_screen.dart';
import 'screens/mypage_tab.dart' show MyPageTab;
import 'services/auth_service.dart';

const forest = Color(0xff123e2c);
const lime = Color(0xffd5f347);
const cream = Color(0xfffff9ec);
const sand = Color(0xfff1ead7);

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RALLY',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: forest, primary: forest),
      scaffoldBackgroundColor: cream,
    ),
    builder: (context, child) => Localizations(
      locale: const Locale('en', 'US'),
      delegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      child: child ?? const SizedBox.shrink(),
    ),
    // [앱 첫 실행] 2초 스플래시 화면 → 로그인 화면 → 기존 메인 화면.
    // 로그아웃 시에는 기존처럼 로그인 화면으로 바로 돌아갑니다.
    home: SplashScreen(
      loginBuilder: (_) => LoginScreen(homeBuilder: (_) => const RallyScreen(), guestBuilder: (_) => const RallyScreen(guest: true)),
    ),
  );
}

class RallyScreen extends StatefulWidget {
  final bool guest;
  const RallyScreen({super.key, this.guest = false});

  @override
  State<RallyScreen> createState() => _RallyScreenState();
}

class _RallyScreenState extends State<RallyScreen>
    with SingleTickerProviderStateMixin {
  static const labels = ['홈', '경기', '영상분석', '모임', '마이페이지'];
  static const icons = [
    Icons.home_outlined,
    Icons.sports_tennis,
    Icons.video_call_outlined,
    Icons.groups_outlined,
    Icons.person_outline,
  ];
  int tab = 0;

  late final AnimationController _shuttleFlight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
    value: 1,
  );
  double _flightFrom = 0;
  double _flightFromLift = 0;
  int _flightTo = 0;

  void select(int value) {
    if (value == tab) return;
    // Restart from the shuttle's current position on fast consecutive taps.
    final airborne = _shuttleFlight.isAnimating;
    final previous = _ShuttleFlightPainter.flightPosition(
      _flightFrom,
      _flightFromLift,
      _flightTo,
      _shuttleFlight.value,
    );
    _flightFrom = airborne ? previous.dx : tab.toDouble();
    _flightFromLift = airborne ? previous.dy : 0;
    _flightTo = value;
    setState(() => tab = value);
    if (MediaQuery.disableAnimationsOf(context)) {
      _shuttleFlight.value = 1;
      return;
    }
    _shuttleFlight.duration = Duration(
      milliseconds: (550 + 55 * (value - _flightFrom).abs()).round(),
    );
    _shuttleFlight.forward(from: 0);
  }

  @override
  void dispose() {
    _shuttleFlight.dispose();
    super.dispose();
  }

  void detail(String title, String message) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              Text(message),
            ],
          ),
        ),
      ),
    );
  }

  Widget tile(String title, String subtitle, IconData icon, VoidCallback tap) {
    return Card(
      color: sand,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon, color: forest),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: tap,
      ),
    );
  }

  Widget hero() => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: SizedBox(
      height: 250,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/rally-hero.png', fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xf5113628), Color(0x30113628)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text(
                  '영상분석',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Text('내 경기, 다시보기', style: TextStyle(color: Colors.white)),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: lime,
                    foregroundColor: forest,
                  ),
                  onPressed: () => select(2),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('분석 화면 열기'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 9),
    child: Text(
      title,
      style: const TextStyle(
        color: forest,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  List<Widget> content() {
    switch (tab) {
      case 0:
        return [
          hero(),
          section('바로가기'),
          tile('경기', '다음 경기 일정 확인', icons[1], () => select(1)),
          tile('모임', '복식 파트너와 동호회 찾기', icons[3], () => select(3)),
          tile(
            '웜업',
            '경기 전 준비운동',
            Icons.self_improvement,
            () => detail('웜업', '어깨와 손목을 가볍게 돌리고, 발목과 종아리를 풀어 주세요.'),
          ),
          section('다음 일정'),
          tile('토요 복식 연습', '토요일 오후 7시 · 예시 일정', Icons.event, () => select(1)),
        ];
      case 1:
        return [
          MatchTab(guest: widget.guest, forestColor: forest, limeColor: lime, sandColor: sand),
        ];
      case 2:
        return [AnalysisTab(guest: widget.guest, forest: forest, lime: lime, sand: sand)];
      case 3:
        return [widget.guest ? const GroupTab(api: GuestGroupApi(), forest: forest, sand: sand) : const GroupTab(forest: forest, sand: sand)];
      case 4:
        return [const MyPageTab()];
      default:
        return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        backgroundColor: cream,
        foregroundColor: forest,
        title: const Text(
          'RALLY',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            fontSize: 30,
          ),
        ),
        actions: [
          if (widget.guest) const Center(child: Text('게스트')),
          if (!widget.guest && AuthService.isAdmin)
            IconButton(
              tooltip: '관리자 회원관리',
              icon: const Icon(Icons.admin_panel_settings),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminMemberScreen()),
              ),
            ),
          IconButton(
            tooltip: '내 프로필',
            onPressed: () => select(4),
            icon: const Icon(Icons.account_circle_outlined),
          ),
          IconButton(
            tooltip: widget.guest ? '로그인 화면으로 돌아가기' : '로그아웃',
            icon: const Icon(Icons.logout),
            onPressed: () {
              if (widget.guest) {
                Navigator.pop(context);
                return;
              }
              AuthService.logout();
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      LoginScreen(homeBuilder: (_) => const RallyScreen(), guestBuilder: (_) => const RallyScreen(guest: true)),
                ),
              );
            },
          ),
        ],
      ),
      body: Builder(
        builder: (context) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              key: ValueKey(tab),
              padding: EdgeInsets.fromLTRB(
                18,
                8,
                18,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              children: [
                if (tab != 0)
                  Text(
                    labels[tab],
                    style: const TextStyle(
                      color: forest,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                if (tab != 0) const SizedBox(height: 14),
                ...content(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 532),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Material(
                  key: const ValueKey('rally-floating-nav'),
                  color: forest,
                  elevation: 12,
                  shadowColor: const Color(0x660d3022),
                  borderRadius: BorderRadius.circular(30),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 5,
                    ),
                    child: Row(
                      children: List.generate(
                        labels.length,
                        (index) => Expanded(
                          child: Semantics(
                            selected: tab == index,
                            button: true,
                            child: InkWell(
                              key: ValueKey('rally-nav-$index'),
                              borderRadius: BorderRadius.circular(24),
                              onTap: () => select(index),
                              child: SizedBox(
                                height: 66,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 230,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      width: 46,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: tab == index
                                            ? lime
                                            : index == 2
                                            ? const Color(0x26d5f347)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      alignment: Alignment.center,
                                      child: AnimatedScale(
                                        scale: tab == index ? 1.12 : 1,
                                        duration: const Duration(
                                          milliseconds: 230,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        child: Icon(
                                          icons[index],
                                          size: 23,
                                          color: tab == index
                                              ? forest
                                              : index == 2
                                              ? lime
                                              : Colors.white70,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        labels[index],
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: tab == index
                                              ? lime
                                              : Colors.white70,
                                          fontWeight: tab == index
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: -96,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _shuttleFlight,
                      builder: (context, _) {
                        final progress = _shuttleFlight.value;
                        if (progress == 0 || progress == 1) {
                          return const SizedBox.expand();
                        }
                        return CustomPaint(
                          key: const ValueKey('rally-shuttle-flight'),
                          painter: _ShuttleFlightPainter(
                            progress: progress,
                            from: _flightFrom,
                            fromLift: _flightFromLift,
                            to: _flightTo,
                            count: labels.length,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a shuttlecock along a short arc without loading an image or blocking
/// taps on the navigation bar. The cork points along the direction of travel.
class _ShuttleFlightPainter extends CustomPainter {
  const _ShuttleFlightPainter({
    required this.progress,
    required this.from,
    required this.fromLift,
    required this.to,
    required this.count,
  });

  final double progress;
  final double from;
  final double fromLift;
  final int to;
  final int count;

  static const double _landingStart = 0.82;

  static Offset flightPosition(
    double from,
    double fromLift,
    int to,
    double progress,
  ) {
    final t = (progress / _landingStart).clamp(0.0, 1.0);
    final height = 37 + 9 * (to - from).abs();
    return Offset(
      from + (to - from) * t,
      fromLift * (1 - t) + 4 * height * t * (1 - t),
    );
  }

  Offset _point(Size size, double time) {
    final position = flightPosition(from, fromLift, to, time);
    return Offset(
      6 + (size.width - 12) * (position.dx + 0.5) / count,
      96 + 24 - position.dy,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress >= _landingStart) {
      final landing = (progress - _landingStart) / (1 - _landingStart);
      final center = _point(size, 1);
      canvas.drawCircle(
        center,
        16 + landing * 19,
        Paint()
          ..color = lime.withValues(alpha: (1 - landing) * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * (1 - landing),
      );
      return;
    }

    final center = _point(size, progress);
    final ahead = _point(size, progress + 0.006);
    final behind = _point(size, math.max(0, progress - 0.006));
    final direction = ahead - behind;

    // Tapered motion trail follows the same trajectory as the shuttlecock.
    for (var i = 6; i >= 1; i--) {
      final time = progress - i * 0.027;
      if (time < 0) continue;
      final start = _point(size, time);
      final end = _point(size, time + 0.016);
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = forest.withValues(alpha: (7 - i) * 0.065)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.5 + (7 - i) * 0.3,
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = lime.withValues(alpha: (7 - i) * 0.115)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.5 + (7 - i) * 0.28,
      );
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(math.atan2(direction.dy, direction.dx));
    canvas.scale(1.25);

    final feathers = Path()
      ..moveTo(1, -4.4)
      ..lineTo(-12, -9)
      ..quadraticBezierTo(-15, -4.5, -14, 0)
      ..quadraticBezierTo(-15, 4.5, -12, 9)
      ..lineTo(1, 4.4)
      ..close();
    final cork = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-1, -5, 9, 5),
      const Radius.circular(5),
    );
    final outline = Paint()
      ..color = forest
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(feathers, Paint()..color = cream);
    canvas.drawPath(feathers, outline);
    for (final rib in [-5.5, 0.0, 5.5]) {
      canvas.drawLine(
        Offset(-12.5, rib),
        Offset(0, rib * 0.28),
        Paint()
          ..color = const Color(0xff9cae9d)
          ..strokeWidth = 0.9,
      );
    }
    canvas.drawRRect(cork, Paint()..color = lime);
    canvas.drawRRect(cork, outline);
    canvas.drawLine(
      const Offset(0, -4.6),
      const Offset(0, 4.6),
      Paint()
        ..color = forest
        ..strokeWidth = 1.8,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ShuttleFlightPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.from != from ||
      oldDelegate.fromLift != fromLift ||
      oldDelegate.to != to ||
      oldDelegate.count != count;
}
