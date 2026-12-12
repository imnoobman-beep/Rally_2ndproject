import 'package:material_ui/material_ui.dart';

class GroupTab extends StatelessWidget {
  const GroupTab({super.key, required this.forest, required this.sand});

  final Color forest;
  final Color sand;

  void detail(BuildContext context, String title, String message) {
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

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      section('파트너 모집'),
      tile(
        '토요일 혼합복식 파트너 모집',
        '랠리체육관 · 1명 모집',
        Icons.group_add_outlined,
        () => detail(context, '파트너 모집', '토요일 오후 7시 · 혼합복식 파트너 1명 · 예시 모집 글'),
      ),
      section('주변 구장과 모임'),
      tile(
        '랠리체육관',
        '실내 코트 4면',
        Icons.place_outlined,
        () => detail(context, '랠리체육관', '실내 코트 4면 · 예시 구장'),
      ),
      tile(
        '토요 배드민턴',
        '정기 모임 · 12명',
        Icons.groups_outlined,
        () => detail(context, '토요 배드민턴', '매주 토요일 오후 7시 · 예시 모임'),
      ),
    ],
  );
}
