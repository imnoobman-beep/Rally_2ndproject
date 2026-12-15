import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/group_personal_api.dart';

class GroupFavoriteButton extends StatefulWidget {
  const GroupFavoriteButton({
    super.key,
    required this.transport,
    required this.target,
    required this.id,
  });
  final GroupClient transport;
  final FavoriteTarget target;
  final int id;

  @override
  State<GroupFavoriteButton> createState() => _GroupFavoriteButtonState();
}

class _GroupFavoriteButtonState extends State<GroupFavoriteButton> {
  late final _api = GroupPersonalApi(widget.transport);
  late Future<bool?> _state = _api.favorite(widget.target, widget.id);
  bool _busy = false;

  void _retry() {
    final request = _api.favorite(widget.target, widget.id)..ignore();
    setState(() {
      _state = request;
    });
  }

  Future<void> _toggle(bool saved) async {
    setState(() => _busy = true);
    try {
      final result = await _api.save(widget.target, widget.id, !saved);
      if (mounted) {
        setState(() {
          _state = Future.value(result);
        });
      }
    } on GroupRequestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool?>(
    future: _state,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return IconButton(
          onPressed: _retry,
          tooltip: '관심 상태 다시 불러오기',
          icon: const Icon(Icons.bookmark_border),
        );
      }
      final saved = snapshot.data;
      if (saved == null) return const SizedBox.shrink();
      return IconButton(
        onPressed: _busy ? null : () => _toggle(saved),
        tooltip: saved ? '관심 해제' : '관심 등록',
        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
      );
    },
  );
}
