import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_board_api.dart';
import '../services/club_finance_api.dart';
import '../services/group_client.dart';
import 'club_board_screen.dart';
import 'group_widgets.dart';

/// Independent previews: a failure in one service does not hide the other.
class ClubHomeSummary extends StatefulWidget {
  const ClubHomeSummary({
    super.key,
    required this.transport,
    required this.clubId,
    required this.onOpenBoard,
    required this.onOpenFinance,
    this.readOnly = false,
  });
  final bool readOnly;
  final GroupClient transport;
  final int clubId;
  final VoidCallback onOpenBoard, onOpenFinance;

  @override
  State<ClubHomeSummary> createState() => _ClubHomeSummaryState();
}

class _ClubHomeSummaryState extends State<ClubHomeSummary> {
  late final _board = ClubBoardApi(widget.transport, widget.clubId);
  late final _finance = ClubFinanceApi(widget.transport, widget.clubId);
  late Future<List<BoardPost>> _posts = _recentPosts();
  late Future<ClubFinance> _charges = _finance.view();

  Future<List<BoardPost>> _recentPosts() async {
    final pages = await Future.wait(BoardCategory.values.map(_board.list));
    final posts = pages.expand((page) => page).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return posts.take(3).toList();
  }

  void _reloadPosts() => setState(() => _posts = _recentPosts()..ignore());
  void _reloadCharges() => setState(() => _charges = _finance.view()..ignore());

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        builder: (_) =>
            ClubBoardPostScreen(api: _board, id: id, readOnly: widget.readOnly),
      ),
    );
    if (mounted) _reloadPosts();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('최근 게시글', style: Theme.of(context).textTheme.titleMedium),
      GroupLoad(
        future: _posts,
        retry: _reloadPosts,
        builder: (posts) => Column(
          children: [
            if (posts.isEmpty) const GroupEmpty('등록된 게시글이 없습니다.'),
            for (final post in posts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(post.title),
                subtitle: Text('${post.category.label} · ${post.author}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(post.id),
              ),
          ],
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: widget.onOpenBoard,
          child: const Text('전체 게시글 보기'),
        ),
      ),
      const Divider(),
      Text('나의 회비·정산', style: Theme.of(context).textTheme.titleMedium),
      GroupLoad(
        future: _charges,
        retry: _reloadCharges,
        builder: (data) {
          if (!data.personalChargesAvailable) {
            return const Text('개인 납부 내역은 서버 업데이트 후 확인할 수 있습니다.');
          }
          final charges = data.personalCharges;
          final unpaid = charges.where((charge) => charge.paidAt == null);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              charges.isEmpty
                  ? '청구된 내역 없음'
                  : '미납 ${groupWon(unpaid.fold<int>(0, (sum, charge) => sum + charge.amount))}',
            ),
            subtitle: Text(
              '미납 ${unpaid.length}건 · 납부 ${charges.length - unpaid.length}건',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onOpenFinance,
          );
        },
      ),
    ],
  );
}
