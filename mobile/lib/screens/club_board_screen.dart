import 'package:material_ui/material_ui.dart';

import '../services/club_board_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import 'group_widgets.dart';

class ClubBoardScreen extends StatefulWidget {
  const ClubBoardScreen({super.key, required this.api, required this.notices});
  final ClubBoardApi api;
  final List<ClubNotice> notices;

  @override
  State<ClubBoardScreen> createState() => _ClubBoardScreenState();
}

class _ClubBoardScreenState extends State<ClubBoardScreen> {
  BoardCategory? _category;
  Future<({List<BoardPost> items, bool hasMore})>? _posts;

  void _select(BoardCategory? category) {
    setState(() {
      _category = category;
      _posts = null;
    });
    if (category != null) _load();
  }

  void _load([List<BoardPost> current = const []]) {
    final category = _category!;
    final result = widget.api
        .list(category, before: current.isEmpty ? null : current.last.id)
        .then(
          (page) => (items: [...current, ...page], hasMore: page.length == 30),
        );
    result.ignore();
    setState(() {
      _posts = result;
    });
  }

  Future<void> _create() async {
    final detail = await Navigator.of(context).push<BoardDetail>(
      MaterialPageRoute(
        builder: (_) => _PostEditor(api: widget.api, category: _category!),
      ),
    );
    if (mounted && detail != null) _load();
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _PostDetails(api: widget.api, id: id),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('동호회 게시판')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('공지사항'),
                selected: _category == null,
                onSelected: (_) => _select(null),
              ),
              for (final category in BoardCategory.values)
                ChoiceChip(
                  label: Text(category.label),
                  selected: _category == category,
                  onSelected: (_) => _select(category),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_posts case final posts?) ...[
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('글쓰기'),
              ),
            ),
            GroupLoad(
              future: posts,
              retry: _load,
              builder: (page) => Column(
                children: [
                  if (page.items.isEmpty) const GroupEmpty('등록된 게시글이 없습니다.'),
                  for (final post in page.items)
                    ListTile(
                      title: Text(post.title),
                      subtitle: Text(
                        '${post.author} · ${groupDate(context, post.createdAt)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(post.id),
                    ),
                  if (page.hasMore)
                    TextButton(
                      onPressed: () => _load(page.items),
                      child: const Text('이전 게시글 더 보기'),
                    ),
                ],
              ),
            ),
          ] else ...[
            if (widget.notices.isEmpty) const GroupEmpty('등록된 공지가 없습니다.'),
            for (final notice in widget.notices)
              Card(
                child: ExpansionTile(
                  title: Text(notice.title),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(notice.body),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    ),
  );
}

class _PostDetails extends StatefulWidget {
  const _PostDetails({required this.api, required this.id});
  final ClubBoardApi api;
  final int id;

  @override
  State<_PostDetails> createState() => _PostDetailsState();
}

class _PostDetailsState extends State<_PostDetails> {
  final _comment = TextEditingController();
  late Future<BoardDetail> _detail = widget.api.detail(widget.id);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _reload() {
    final fresh = widget.api.detail(widget.id);
    fresh.ignore();
    setState(() {
      _detail = fresh;
    });
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on GroupRequestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showResult(BoardDetail detail) {
    if (mounted) {
      setState(() {
        _detail = Future.value(detail);
      });
    }
  }

  Future<void> _edit(BoardPost post) async {
    final result = await Navigator.of(context).push<BoardDetail>(
      MaterialPageRoute(
        builder: (_) => _PostEditor(
          api: widget.api,
          category: post.category,
          initial: post,
        ),
      ),
    );
    if (result != null) _showResult(result);
  }

  Future<void> _delete({BoardComment? comment}) async {
    final confirm = await confirmGroupAction(
      context,
      comment == null ? '게시글을 삭제할까요?' : '댓글을 삭제할까요?',
      '삭제',
    );
    if (!mounted || !confirm) return;
    await _change(() async {
      if (comment == null) {
        await widget.api.remove(widget.id);
        if (mounted) Navigator.of(context).pop();
      } else {
        _showResult(await widget.api.removeComment(widget.id, comment.id));
      }
    });
  }

  Future<void> _writeComment() async {
    final body = _comment.text.trim();
    if (body.isEmpty) return;
    await _change(() async {
      final detail = await widget.api.comment(widget.id, body);
      if (!mounted) return;
      _comment.clear();
      _showResult(detail);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('게시글')),
    body: SafeArea(
      child: GroupLoad(
        future: _detail,
        retry: _reload,
        builder: (detail) {
          final post = detail.post;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(post.category.label),
              Text(
                post.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('${post.author} · ${groupDate(context, post.createdAt)}'),
              const SizedBox(height: 16),
              SelectableText(post.body),
              if (post.canEdit || post.canDelete)
                Wrap(
                  children: [
                    if (post.canEdit)
                      TextButton(
                        onPressed: _busy ? null : () => _edit(post),
                        child: const Text('글 수정'),
                      ),
                    if (post.canDelete)
                      TextButton(
                        onPressed: _busy ? null : () => _delete(),
                        child: const Text('글 삭제'),
                      ),
                  ],
                ),
              const Divider(height: 32),
              Text(
                '댓글 ${detail.comments.length}개',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final comment in detail.comments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(comment.body),
                  subtitle: Text(
                    '${comment.author} · ${groupDate(context, comment.createdAt)}',
                  ),
                  trailing: comment.canDelete
                      ? IconButton(
                          tooltip: '댓글 삭제',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: _busy
                              ? null
                              : () => _delete(comment: comment),
                        )
                      : null,
                ),
              TextField(
                controller: _comment,
                enabled: !_busy,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '댓글 내용'),
              ),
              if (_error case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              FilledButton(
                onPressed: _busy ? null : _writeComment,
                child: const Text('댓글 등록'),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _PostEditor extends StatefulWidget {
  const _PostEditor({required this.api, required this.category, this.initial});
  final ClubBoardApi api;
  final BoardCategory category;
  final BoardPost? initial;

  @override
  State<_PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<_PostEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _body = TextEditingController(text: widget.initial?.body);
  late BoardCategory _category = widget.category;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final detail = await widget.api.save(
        _category,
        _title.text.trim(),
        _body.text.trim(),
        id: widget.initial?.id,
      );
      if (mounted) Navigator.of(context).pop(detail);
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.initial == null ? '게시글 작성' : '게시글 수정')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            DropdownButtonFormField<BoardCategory>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: '게시판'),
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _category = value!),
              items: [
                for (final category in BoardCategory.values)
                  DropdownMenuItem(
                    value: category,
                    child: Text(category.label),
                  ),
              ],
            ),
            TextFormField(
              controller: _title,
              enabled: !_busy,
              maxLength: 120,
              decoration: const InputDecoration(labelText: '제목'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? '제목을 입력해 주세요.' : null,
            ),
            TextFormField(
              controller: _body,
              enabled: !_busy,
              maxLength: 3000,
              minLines: 5,
              maxLines: 10,
              decoration: const InputDecoration(labelText: '내용'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? '내용을 입력해 주세요.' : null,
            ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    ),
  );
}
