import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'screens/group_tab.dart';
import 'screens/match_tab.dart';
import 'screens/login_screen.dart';
import 'screens/admin_member_screen.dart';
import 'services/auth_service.dart';
import 'services/analysis_api.dart';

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
    home: LoginScreen(homeBuilder: (_) => const RallyScreen()),
  );
}

class RallyScreen extends StatefulWidget {
  const RallyScreen({super.key});

  @override
  State<RallyScreen> createState() => _RallyScreenState();
}

class _RallyScreenState extends State<RallyScreen> {
  static const labels = ['홈', '경기', '영상분석', '모임', '마이페이지'];
  static const icons = [
    Icons.home_outlined,
    Icons.sports_tennis,
    Icons.video_call_outlined,
    Icons.groups_outlined,
    Icons.person_outline,
  ];
  int tab = 0;
  final ImagePicker picker = ImagePicker();

  XFile? selectedVideo;

  bool isUploading = false;
  Future<void> pickVideo() async {
    //갤러리에서 영상 선택
    final XFile? video = await picker.pickVideo(source: ImageSource.gallery);
    //선택취소시 종료
    if (video == null || !mounted) return;
    //선택한 영상 저장
    setState(() {
      selectedVideo = video;
    });
    debugPrint('영상 이름: ${video.name}');
    debugPrint('영상 경로: ${video.path}');
  }

  // 영상 업로드 및 분석 시작
  Future<void> startAnalysis() async {
    final video = selectedVideo;

    // 영상 미선택 및 중복 요청 방지
    if (video == null || isUploading) return;

    setState(() {
      isUploading = true;
    });

    try {
      // Spring 서버에 영상 전송
      final result = await AnalysisApi.uploadVideo(video);

      debugPrint('영상 ID: ${result['videoId']}');
      debugPrint('분석 상태: ${result['status']}');

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상 업로드 완료! 분석을 시작합니다.')));
    } catch (e) {
      debugPrint('오류 발생: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('영상 업로드에 실패했습니다.')));
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
        });
      }
    }
  }

  void select(int value) => setState(() => tab = value);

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
          const MatchTab(forestColor: forest, limeColor: lime, sandColor: sand),
        ];
      case 2:
        return [
          heroIntro(),
          section('최근 분석'),
          tile(
            '복식 경기 하이라이트',
            '예시 영상 · 선수 자세 비교',
            Icons.slow_motion_video,
            () => detail('복식 경기 하이라이트', '분석 결과 재생은 영상 분석 서버를 연결하면 사용할 수 있습니다.'),
          ),
        ];
      case 3:
        return [const GroupTab(forest: forest, sand: sand)];
      default:
        return [
          tile(
            '랠리 플레이어',
            '선호 종목 · 복식',
            Icons.account_circle_outlined,
            () => detail('내 프로필', '복식 · 랠리체육관 · 예시 프로필'),
          ),
          section('내 기록'),
          tile(
            '대회 참가 기록',
            '구민 대회 · 복식 8강',
            Icons.emoji_events_outlined,
            () => detail('대회 참가 기록', '구민 대회 복식 8강 · 예시 기록'),
          ),
          tile(
            '개인 기록',
            '주말 연습 메모',
            Icons.edit_note,
            () => detail('주말 연습 메모', '타구 후 다음 공을 준비하는 동작을 영상으로 돌아보기.'),
          ),
          tile(
            '내 사진과 영상',
            '경기 하이라이트',
            Icons.photo_library_outlined,
            () => detail('내 사진과 영상', '미디어 저장은 Spring 연동 단계에서 제공됩니다.'),
          ),
        ];
    }
  }

  Widget heroIntro() => Card(
    color: sand,
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.video_library_outlined, size: 46, color: forest),
          const SizedBox(height: 12),
          const Text(
            '경기 영상 분석',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          // 영상 선택 전
          if (selectedVideo == null)
            FilledButton.icon(
              onPressed: pickVideo,
              icon: const Icon(Icons.video_call_outlined),
              label: const Text('영상 선택'),
            )
          // 영상 선택 후
          else ...[
            // 선택한 영상 이름
            Text(
              selectedVideo!.name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            // 분석 시작 버튼
            FilledButton.icon(
              onPressed: isUploading ? null : startAnalysis,
              style: FilledButton.styleFrom(
                backgroundColor: lime,
                foregroundColor: forest,
              ),
              icon: isUploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded),

              label: Text(
                isUploading ? '업로드 중...' : '분석 시작',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),

            // 영상 다시 선택
            TextButton(onPressed: isUploading ? null : pickVideo, child: const Text('다시 선택')),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            key: ValueKey(tab),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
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
      bottomNavigationBar: Material(
        color: cream,
        elevation: 8,
        child: SafeArea(
          top: false,
          child: Row(
            children: List.generate(
              labels.length,
              (index) => Expanded(
                child: Semantics(
                  selected: tab == index,
                  button: true,
                  child: InkWell(
                    onTap: () => select(index),
                    child: SizedBox(
                      height: 78,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (index == 2)
                            CircleAvatar(
                              radius: 23,
                              backgroundColor: lime,
                              foregroundColor: forest,
                              child: Icon(icons[index]),
                            )
                          else
                            Icon(
                              icons[index],
                              color: tab == index ? forest : Colors.black54,
                            ),
                          const SizedBox(height: 4),
                          FittedBox(
                            child: Text(
                              labels[index],
                              style: TextStyle(
                                fontSize: 11,
                                color: forest,
                                fontWeight: tab == index || index == 2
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
    );
  }
}
