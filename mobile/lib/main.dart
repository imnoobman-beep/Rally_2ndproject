import 'theme/app_text.dart';

import 'services/guest_group_api.dart';
import 'design/rally_theme.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/screens/analysis_tab.dart';

import 'screens/group_tab.dart';
import 'screens/home_tab.dart';
import 'screens/match_tab.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/admin_member_screen.dart';
import 'screens/club_proximity_celebration.dart';
import 'screens/club_proximity_screen.dart';
import 'screens/club_proximity_widgets.dart';
import 'screens/mypage_tab.dart' show MyPageTab, openTournamentRecords;
import 'services/auth_service.dart';
import 'services/group_client.dart';
import 'services/proximity/club_proximity_api.dart';
import 'services/rally_calendar.dart';
import 'screens/group_schedule.dart';
import 'services/social_login.dart'
    if (dart.library.js_interop) 'services/social_login_web.dart';

const forest = Color(0xff123e2c);
const lime = Color(0xffd5f347);
const cream = RallyDesign.background;
const sand = RallyDesign.surface;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeSocialLogin();
  runApp(const MyApp());
}

final Future<void> _loginRestored = AuthService.restoreLogin();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'RALLY',
    debugShowCheckedModeBanner: false,
    theme: RallyDesign.theme(),
    builder: (context, child) => Localizations(
      locale: const Locale('en', 'US'),
      delegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      child: ProximityCelebrationLayer(child: child ?? const SizedBox.shrink()),
    ),
    // [앱 첫 실행] 2초 스플래시 화면 → 로그인 화면 → 기존 메인 화면.
    // 로그아웃 시에는 기존처럼 로그인 화면으로 바로 돌아갑니다.
    // 이전 로그인이 서버에 남아 있으면 로그인 화면을 건너뜁니다.
    home: SplashScreen(
      ready: _loginRestored,
      loginBuilder: (_) => AuthService.isLoggedIn
          ? const RallyScreen()
          : LoginScreen(
              homeBuilder: (_) => const RallyScreen(),
              guestBuilder: (_) => const RallyScreen(guest: true),
            ),
    ),
  );
}

const _proximityApi = ClubProximityApi(GroupClient());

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
  int _matchRefresh = 0;
  late final RallyCalendar _calendar = RallyCalendar(
    guest: widget.guest,
    memberId: AuthService.currentId,
  );

  // [좌우 슬라이드] 버튼과 손가락 스와이프가 동일한 PageView를 이동시킵니다.
  final PageController _pageController = PageController();
  late final ScrollController _homeScroll = ScrollController()
    ..addListener(_homeScrolled);
  bool _showHomeTop = false;
  // 탭 내용이 바깥 목록의 스크롤 위치를 자기 값으로 읽지 않도록 저장소를 나눕니다.
  final PageStorageBucket _contentStorage = PageStorageBucket();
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
      if (value == 1) _matchRefresh++;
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
        if (changed && destination == 1) _matchRefresh++;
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

  void _homeScrolled() {
    final show = _homeScroll.hasClients && _homeScroll.offset > 320;
    if (mounted && show != _showHomeTop) setState(() => _showHomeTop = show);
  }

  Future<void> _scrollHomeToTop() async {
    if (!_homeScroll.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _homeScroll.jumpTo(0);
      return;
    }
    await _homeScroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _homeScroll.dispose();
    // 페이지 이동 컨트롤러도 화면 종료 시 정리합니다.
    _calendar.dispose();
    _pageController.dispose();
    _shuttleFlight.dispose();
    super.dispose();
  }

  Future<void> _openCalendar({bool showTournament = true}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (context) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * 0.84,
          ),
          child: ListView(
            shrinkWrap: true,
            primary: false,
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              MediaQuery.paddingOf(context).bottom + 16,
            ),
            children: [
              if (showTournament)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    openTournamentRecords(this.context, _calendar);
                  },
                  icon: const Icon(Icons.emoji_events_outlined),
                  label: const Text('대회 참가 기록'),
                ),
              GroupCalendarPanel(calendar: _calendar),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() => _matchRefresh++);
  }

  Widget _pageHeading(int pageIndex) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        labels[pageIndex],
        style: const TextStyle(
          fontFamily: AppText.family,
          fontSize: AppText.titleSize,
          fontWeight: AppText.titleWeight,
          color: RallyDesign.text,
        ),
      ),
      if (pageIndex == 1)
        IconButton.filledTonal(
          tooltip: '경기 달력 열기',
          onPressed: _openCalendar,
          style: IconButton.styleFrom(
            backgroundColor: RallyDesign.raised,
            foregroundColor: lime,
          ),
          icon: const Icon(Icons.calendar_month_outlined),
        ),
    ],
  );

  List<Widget> content(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return [
          HomeTab(
            guest: widget.guest,
            active: tab == 0,
            onCalendar: () => _openCalendar(showTournament: false),
            onOpenGroups: () => select(3),
          ),
        ];
      case 1:
        return [
          MatchTab(
            guest: widget.guest,
            currentUserId: AuthService.currentId,
            calendar: _calendar,
            refresh: _matchRefresh,
            forestColor: forest,
            limeColor: lime,
            sandColor: sand,
          ),
        ];
      case 2:
        return [
          AnalysisTab(
            guest: widget.guest,
            forest: RallyDesign.green,
            lime: lime,
            sand: sand,
          ),
        ];
      case 3:
        return [
          widget.guest
              ? GroupTab(
                  api: const GuestGroupApi(),
                  forest: RallyDesign.green,
                  sand: sand,
                  calendar: _calendar,
                )
              : GroupTab(
                  forest: RallyDesign.green,
                  sand: sand,
                  calendar: _calendar,
                ),
        ];
      case 4:
        return [MyPageTab(calendar: _calendar, guest: widget.guest)];
      default:
        return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        backgroundColor: RallyDesign.bar,
        foregroundColor: RallyDesign.text,
        title: const Text(
          'RALLY',
          style: TextStyle(
            fontFamily: AppText.family,
            fontSize: AppText.titleSize,
            fontWeight: AppText.titleWeight,
            fontStyle: FontStyle.italic,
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
          if (!widget.guest && AuthService.isLoggedIn)
            ProximityHeaderButton(
              api: _proximityApi,
              onOpen: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const ClubProximityScreen(api: _proximityApi),
                ),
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
            onPressed: () async {
              if (widget.guest) {
                Navigator.pop(context);
                return;
              }
              final success = await AuthService.logout();
              if (!context.mounted) return;
              if (!success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('로그아웃에 실패했습니다. 다시 시도해 주세요.')),
                );
                return;
              }
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => LoginScreen(
                    homeBuilder: (_) => const RallyScreen(),
                    guestBuilder: (_) => const RallyScreen(guest: true),
                  ),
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
                  controller: pageIndex == 0 ? _homeScroll : null,
                  // 페이지마다 독립된 세로 스크롤을 사용합니다.
                  primary: false,
                  padding: EdgeInsets.fromLTRB(
                    18,
                    8,
                    18,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    if (pageIndex != 0 && pageIndex != 3)
                      _pageHeading(pageIndex),
                    if (pageIndex != 0 && pageIndex != 3)
                      const SizedBox(height: 14),
                    for (final child in content(pageIndex))
                      PageStorage(bucket: _contentStorage, child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: tab == 0 && _showHomeTop
          ? FloatingActionButton.small(
              tooltip: '맨 위로 이동',
              onPressed: _scrollHomeToTop,
              foregroundColor: RallyDesign.ink,
              backgroundColor: RallyDesign.lime,
              child: const Icon(Icons.keyboard_arrow_up),
            )
          : null,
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
                  color: RallyDesign.bar,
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
                                          fontFamily: AppText.family,
                                          fontSize: AppText.itemSize,
                                          fontWeight: AppText.itemWeight,
                                          color: Color.lerp(
                                            Colors.white70,
                                            lime,
                                            _menuWeight(index),
                                          ),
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
