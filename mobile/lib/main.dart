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
      loginBuilder: (_) => LoginScreen(homeBuilder: (_) => const RallyScreen()),
    ),
  );
}

class RallyScreen extends StatefulWidget {
  const RallyScreen({super.key});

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

  // [좌우 슬라이드] 버튼과 손가락 스와이프가 동일한 PageView를 이동시킵니다.
  final PageController _pageController = PageController();
  bool _swiping = false;
  int _swipeOrigin = 0;
  double _swipePage = 0;
  bool _swipeRight = true;
  bool _buttonScrolling = false;
  int _buttonScrollVersion = 0;

  // 드래그 중에는 소수점 페이지 위치로 두 메뉴 사이의 강조 정도를 계산합니다.
  double _menuWeight(int index) => _swiping
      ? (1 - (_swipePage - index).abs()).clamp(0.0, 1.0)
      : (tab == index ? 1.0 : 0.0);

  late final AnimationController _shuttleFlight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
    value: 1,
  );
  double _flightFrom = 0;
  double _flightFromLift = 0;
  int _flightTo = 0;

  void select(int value) {
    if (value == tab && !_swiping) return;
    // Restart from the shuttle's current position on fast consecutive taps.
    final airborne = _shuttleFlight.isAnimating;
    final previous = _ShuttleFlightPainter.flightPosition(
      _flightFrom,
      _flightFromLift,
      _flightTo,
      _shuttleFlight.value,
    );
    final swipeFlight = _swipeFlight();
    final swipePosition = swipeFlight == null
        ? Offset(_swipePage, 0)
        : _ShuttleFlightPainter.flightPosition(
            swipeFlight.from,
            0,
            swipeFlight.to,
            swipeFlight.progress,
          );
    _flightFrom = _swiping
        ? swipePosition.dx
        : (airborne ? previous.dx : tab.toDouble());
    _flightFromLift = _swiping
        ? swipePosition.dy
        : (airborne ? previous.dy : 0);
    _flightTo = value;
    // 버튼을 누르면 수동 드래그 효과를 종료하고 화면과 셔틀콕을 함께 이동합니다.
    setState(() {
      _swiping = false;
      tab = value;
    });
    // 버튼으로 여러 페이지를 넘을 때 중간 페이지를 새 선택으로 처리하지 않습니다.
    final version = ++_buttonScrollVersion;
    _buttonScrolling = _pageController.hasClients;
    if (MediaQuery.disableAnimationsOf(context)) {
      _shuttleFlight.value = 1;
      if (_pageController.hasClients) _pageController.jumpToPage(value);
      _buttonScrolling = false;
      return;
    }
    _shuttleFlight.duration = Duration(
      milliseconds: (550 + 55 * (value - _flightFrom).abs()).round(),
    );
    _shuttleFlight.forward(from: 0);
    if (_pageController.hasClients) {
      _pageController
          .animateToPage(
            value,
            duration: _shuttleFlight.duration!,
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted && version == _buttonScrollVersion) {
              _buttonScrolling = false;
            }
          });
    }
  }

  // [슬라이드 효과] PageView의 실제 위치를 기존 셔틀콕 비행 경로에 연결합니다.
  // 왼쪽/오른쪽 어느 방향으로 밀어도 현재 두 메뉴 사이에서 비행합니다.
  ({double from, int to, double progress})? _swipeFlight() {
    if (!_swiping || (_swipePage - _swipeOrigin).abs() < 0.001) return null;
    final right = _swipeRight;
    final from = right ? _swipePage.floorToDouble() : _swipePage.ceilToDouble();
    final to = right ? _swipePage.ceil() : _swipePage.floor();
    if (from == to) return null;
    return (
      from: from,
      to: to,
      progress: (_swipePage - from).abs() * _ShuttleFlightPainter._landingStart,
    );
  }

  // [제스처 연동] 가장 바깥 PageView의 수평 스크롤만 감지합니다.
  // 경기 필터 등 각 화면 내부의 가로 스크롤/세로 스크롤은 제외합니다.
  bool _onPageScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics is! PageMetrics) {
      return false;
    }
    final page = (notification.metrics as PageMetrics).page;
    if (page == null) return false;
    final position = page.clamp(0.0, labels.length - 1.0);
    final userDrag =
        (notification is ScrollStartNotification &&
            notification.dragDetails != null) ||
        (notification is ScrollUpdateNotification &&
            notification.dragDetails != null);
    if (!_swiping &&
        (userDrag ||
            (!_buttonScrolling && notification is ScrollStartNotification))) {
      // 버튼 애니메이션 도중 직접 화면을 잡아도 현재 위치부터 이어집니다.
      ++_buttonScrollVersion;
      _buttonScrolling = false;
      _shuttleFlight.stop();
      _shuttleFlight.value = 1;
      setState(() {
        _swiping = true;
        _swipeOrigin = position.round();
        _swipePage = position;
        _swipeRight = position >= _swipeOrigin;
      });
    } else if (_swiping && notification is ScrollUpdateNotification) {
      setState(() {
        // 중간에 손가락을 반대로 움직이면 셔틀콕의 방향도 즉시 반전합니다.
        if ((position - _swipePage).abs() > 0.001) {
          _swipeRight = position > _swipePage;
        }
        _swipePage = position;
      });
    }
    if (_swiping && notification is ScrollEndNotification) {
      final destination = position.round();
      final changed = destination != _swipeOrigin;
      setState(() {
        tab = destination;
        _swiping = false;
        _swipePage = destination.toDouble();
      });
      // 취소된 슬라이드는 원래 메뉴로 복귀하고, 성공한 경우 착지 파문을 표시합니다.
      if (changed && !MediaQuery.disableAnimationsOf(context)) {
        _flightFrom = destination.toDouble();
        _flightFromLift = 0;
        _flightTo = destination;
        _shuttleFlight.duration = const Duration(milliseconds: 720);
        _shuttleFlight.forward(from: _ShuttleFlightPainter._landingStart);
      }
    }
    return false;
  }

  @override
  void dispose() {
    // 페이지 이동 컨트롤러도 화면 종료 시 정리합니다.
    _pageController.dispose();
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

  // [페이지별 화면] 선택 상태가 아니라 각 페이지의 고유 번호로 콘텐츠를 생성합니다.
  List<Widget> content(int pageIndex) {
    switch (pageIndex) {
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
          const MatchTab(forestColor: forest, limeColor: lime, sandColor: sand),
        ];
      case 2:
        return [const AnalysisTab(forest: forest, lime: lime, sand: sand)];
      case 3:
        return [const GroupTab(forest: forest, sand: sand)];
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
          if (AuthService.isAdmin)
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
            tooltip: '로그아웃',
            icon: const Icon(Icons.logout),
            onPressed: () {
              AuthService.logout();
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      LoginScreen(homeBuilder: (_) => const RallyScreen()),
                ),
              );
            },
          ),
        ],
      ),
      // [좌우 슬라이드] 기존 세로 ListView를 페이지별로 유지하고 바깥에 PageView를 배치합니다.
      body: NotificationListener<ScrollNotification>(
        onNotification: _onPageScroll,
        child: PageView.builder(
          key: const ValueKey('rally-page-view'),
          controller: _pageController,
          itemCount: labels.length,
          itemBuilder: (context, pageIndex) => _RallyTabPage(
            key: ValueKey('rally-page-$pageIndex'),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  key: PageStorageKey('rally-scroll-$pageIndex'),
                  // 페이지마다 독립된 세로 스크롤을 사용합니다.
                  primary: false,
                  padding: EdgeInsets.fromLTRB(
                    18,
                    8,
                    18,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    if (pageIndex != 0)
                      Text(
                        labels[pageIndex],
                        style: const TextStyle(
                          color: forest,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    if (pageIndex != 0) const SizedBox(height: 14),
                    ...content(pageIndex),
                  ],
                ),
              ),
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
                            selected:
                                (_swiping ? _swipePage.round() : tab) == index,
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
                                      // 스와이프 중에는 손가락 위치에 즉시 반응하고 버튼은 기존 효과를 유지합니다.
                                      duration: _swiping
                                          ? Duration.zero
                                          : const Duration(milliseconds: 230),
                                      curve: Curves.easeOutCubic,
                                      width: 46,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: Color.lerp(
                                          index == 2
                                              ? const Color(0x26d5f347)
                                              : Colors.transparent,
                                          lime,
                                          _menuWeight(index),
                                        ),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      alignment: Alignment.center,
                                      child: AnimatedScale(
                                        scale: 1 + 0.12 * _menuWeight(index),
                                        duration: _swiping
                                            ? Duration.zero
                                            : const Duration(milliseconds: 230),
                                        curve: Curves.easeOutCubic,
                                        child: Icon(
                                          icons[index],
                                          size: 23,
                                          color: Color.lerp(
                                            index == 2 ? lime : Colors.white70,
                                            forest,
                                            _menuWeight(index),
                                          ),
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
                                          color: Color.lerp(
                                            Colors.white70,
                                            lime,
                                            _menuWeight(index),
                                          ),
                                          fontWeight: _menuWeight(index) >= 0.5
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
                        // [공통 셔틀콕] 스와이프 시 실제 페이지 진행률로 기존 Painter를 그립니다.
                        if (_swiping) {
                          final flight = _swipeFlight();
                          if (flight == null ||
                              MediaQuery.disableAnimationsOf(context)) {
                            return const SizedBox.expand();
                          }
                          return CustomPaint(
                            key: const ValueKey('rally-shuttle-flight'),
                            painter: _ShuttleFlightPainter(
                              progress: flight.progress,
                              from: flight.from,
                              fromLift: 0,
                              to: flight.to,
                              count: labels.length,
                            ),
                          );
                        }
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

// [페이지 상태 유지] 탭을 다시 방문할 때 기존 화면 입력값과 상태를 유지합니다.
class _RallyTabPage extends StatefulWidget {
  const _RallyTabPage({super.key, required this.child});

  final Widget child;

  @override
  State<_RallyTabPage> createState() => _RallyTabPageState();
}

class _RallyTabPageState extends State<_RallyTabPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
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
