import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rally_mobile/main.dart';
import 'package:rally_mobile/screens/group_tab.dart';

void main() {
  testWidgets('탭 화면의 내용은 바깥 목록의 스크롤 위치를 읽지 않는다', (t) async {
    await t.pumpWidget(const MaterialApp(home: RallyScreen(guest: true)));
    await t.pump(const Duration(seconds: 1));
    t.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(3);
    await t.pump();
    await t.pump(const Duration(seconds: 1));

    final list = find.byKey(const PageStorageKey('rally-scroll-3'));
    final position = t
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    // 스크롤이 끝날 때처럼 현재 위치를 저장합니다.
    position.didEndScroll();
    final outer = t.element(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    expect(PageStorage.of(outer).readState(outer), isA<double>());

    final content = t.element(find.byType(GroupTab));
    expect(PageStorage.of(content).readState(content), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
