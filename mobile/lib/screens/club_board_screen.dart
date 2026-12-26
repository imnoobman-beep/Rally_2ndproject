import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_board_api.dart';
import '../services/club_community_api.dart';
import '../services/group_client.dart';
import 'group_widgets.dart';

class ClubBoardPanel extends StatefulWidget {
  const ClubBoardPanel({
    super.key,
    required this.api,
    required this.notices,
    this.onCreateNotice,
    this.onEditNotice,
    this.onDeleteNotice,
    this.readOnly = false,
    this.onAuthorizationFailure,
    this.initialCategory,
    this.onCategoryChanged,
  });
  final ClubBoardApi api;
  final List<ClubNotice> notices;
  final VoidCallback? onCreateNotice;
  final ValueChanged<ClubNotice>? onEditNotice, onDeleteNotice;
  final bool readOnly;
  final VoidCallback? onAuthorizationFailure;
  final BoardCategory? initialCategory;
  final ValueChanged<BoardCategory?>? onCategoryChanged;

  @override
  State<ClubBoardPanel> createState() => _ClubBoardPanelState();
}

class _ClubBoardPanelState extends State<ClubBoardPanel> {
  BoardCategory? _category;
  Future<({List<BoardPost> items, bool hasMore})>? _posts;
  bool _checking = false;
  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    if (_category != null) _load();
  }

  void _select(BoardCategory? category) {
    if (_category == category) return;
    widget.onCategoryChanged?.call(category);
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
        )
        .catchError((Object error) {
          if (error is GroupRequestException &&
              error.isAuthorizationFailure &&
              mounted) {
            widget.onAuthorizationFailure?.call();
          }
          throw error;
        });
    result.ignore();
    setState(() {
      _posts = result;
    });
  }

  Future<void> _create() async {
    final category = _category;
    if (category == null || _checking) return;
    setState(() => _checking = true);
    try {
      await widget.api.list(category);
    } on GroupRequestException catch (error) {
      if (mounted) {
        if (error.isAuthorizationFailure) widget.onAuthorizationFailure?.call();
        if (_category != null) _load();
      }
      return;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    if (!mounted || _category != category) return;
    await Navigator.of(context).push<BoardDetail>(
      glassPopupRoute(
        context,
        builder: (_) => _PostEditor(api: widget.api, category: category),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push<void>(
      glassPopupRoute(
        context,
        builder: (_) => ClubBoardPostScreen(
          api: widget.api,
          id: id,
          readOnly: widget.readOnly,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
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
        GroupLoad(
          future: posts,
          retry: _load,
          builder: (page) => Column(
            children: [
              if (!widget.readOnly)
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _checking ? null : _create,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('글쓰기'),
                  ),
                ),
              if (page.items.isEmpty) const GroupEmpty('등록된 게시글이 없습니다.'),
              for (final post in page.items)
                ListTile(
                  title: Text(post.title),
                  subtitle: Text(
                    '${post.author} · ${groupDate(context, post.createdAt)}',
                  ),
                  trailing: Icon(
                    post.hasImage ? Icons.image_outlined : Icons.chevron_right,
                  ),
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
        if (widget.onCreateNotice != null)
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: widget.onCreateNotice,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('공지 쓰기'),
            ),
          ),
        if (widget.notices.isEmpty) const GroupEmpty('등록된 공지가 없습니다.'),
        for (final notice in widget.notices)
          Card(
            child: ExpansionTile(
              title: Text(notice.title),
              subtitle: notice.createdAt == null
                  ? null
                  : Text(
                      '${groupDate(context, notice.createdAt!)}${notice.edited ? ' · 수정됨' : ''}',
                    ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(notice.body),
                  ),
                ),
                if (notice.id != null &&
                    (widget.onEditNotice != null ||
                        widget.onDeleteNotice != null))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Wrap(
                        children: [
                          TextButton(
                            onPressed: widget.onEditNotice == null
                                ? null
                                : () => widget.onEditNotice!(notice),
                            child: const Text('공지 수정'),
                          ),
                          TextButton(
                            onPressed: widget.onDeleteNotice == null
                                ? null
                                : () => widget.onDeleteNotice!(notice),
                            child: const Text('공지 삭제'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ],
  );
}

class ClubBoardPostScreen extends StatefulWidget {
  const ClubBoardPostScreen({
    super.key,
    required this.api,
    required this.id,
    this.readOnly = false,
  });
  final bool readOnly;
  final ClubBoardApi api;
  final int id;

  @override
  State<ClubBoardPostScreen> createState() => _PostDetailsState();
}

class _PostDetailsState extends State<ClubBoardPostScreen> {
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
      if (mounted) {
        if (error.isAuthorizationFailure) _reload();
        setState(() => _error = error.message);
      }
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
      glassPopupRoute(
        context,
        builder: (_) => _PostEditor(
          api: widget.api,
          category: post.category,
          initial: post,
        ),
      ),
    );
    if (mounted) {
      if (result != null) {
        _showResult(result);
      } else {
        _reload();
      }
    }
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
              if (post.imageBytes case final image?) ...[
                const SizedBox(height: 16),
                _BoardImage(image: image),
              ] else if (post.hasImage)
                const Text('첨부 이미지를 불러오지 못했습니다.'),
              if ((post.canEdit && !widget.readOnly) || post.canDelete)
                Wrap(
                  children: [
                    if (post.canEdit && !widget.readOnly)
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
              if (!widget.readOnly)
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
              if (!widget.readOnly)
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
  late Uint8List? _image = widget.initial?.imageBytes;
  bool _imageChanged = false;
  bool _picking = false;

  Future<void> _pickImage() async {
    if (_busy || _picking || _denied) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (!mounted || selected == null) return;
      if (await selected.length() > 1024 * 1024) {
        setState(() => _error = '이미지는 1MB 이하로 첨부해 주세요.');
        return;
      }
      final bytes = await selected.readAsBytes();
      if (!mounted) return;
      final png =
          bytes.length >= 8 &&
          bytes[0] == 137 &&
          bytes[1] == 80 &&
          bytes[2] == 78 &&
          bytes[3] == 71;
      final jpeg =
          bytes.length >= 3 &&
          bytes[0] == 255 &&
          bytes[1] == 216 &&
          bytes[2] == 255;
      if (bytes.length > 1024 * 1024 || (!png && !jpeg)) {
        setState(() => _error = '1MB 이하의 JPEG 또는 PNG 이미지를 선택해 주세요.');
        return;
      }
      setState(() {
        _image = bytes;
        _imageChanged = true;
      });
    } catch (_) {
      if (mounted) setState(() => _error = '이미지를 선택할 수 없습니다. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  bool _busy = false;
  bool _denied = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _picking || _denied || !_form.currentState!.validate()) return;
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
        image: _image,
        updateImage: _imageChanged,
      );
      if (mounted) Navigator.of(context).pop(detail);
    } on GroupRequestException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _denied = error.isAuthorizationFailure;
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
            if (_image case final image?) _BoardImage(image: image),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy || _picking || _denied ? null : _pickImage,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    _picking
                        ? '이미지 선택 중…'
                        : _image == null
                        ? '이미지 첨부'
                        : '이미지 교체',
                  ),
                ),
                if (_image != null ||
                    (!_imageChanged && widget.initial?.hasImage == true))
                  TextButton(
                    onPressed: _busy || _picking || _denied
                        ? null
                        : () => setState(() {
                            _image = null;
                            _imageChanged = true;
                          }),
                    child: const Text('첨부 삭제'),
                  ),
              ],
            ),
            const Text('JPEG/PNG 1장 · 최대 1MB'),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: _busy || _picking || _denied ? null : _save,
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BoardImage extends StatelessWidget {
  const _BoardImage({required this.image});
  final Uint8List image;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: Image.memory(
        image,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Text('첨부 이미지를 표시할 수 없습니다.'),
      ),
    ),
  );
}
