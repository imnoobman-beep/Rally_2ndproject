import 'dart:convert';
import 'dart:typed_data';

import 'group_client.dart';

enum BoardCategory {
  general('GENERAL', '자유게시판'),
  review('REVIEW', '활동 후기');

  const BoardCategory(this.code, this.label);
  final String code, label;
}

class BoardPost {
  BoardPost.fromJson(Object? value) : this._(GroupClient.object(value));
  BoardPost._(Map<String, dynamic> data)
    : id = data['id'] as int,
      category = BoardCategory.values.firstWhere(
        (item) => item.code == data['category'],
      ),
      title = data['title'] as String,
      body = data['body'] as String,
      author = data['author'] as String,
      createdAt = DateTime.parse(data['createdAt'] as String).toLocal(),
      canEdit = data['canEdit'] == true,
      canDelete = data['canDelete'] == true,
      hasImage = data['hasImage'] == true,
      imageBytes = _image(data['imageBase64']);

  final int id;
  final BoardCategory category;
  final String title, body, author;
  final DateTime createdAt;
  final bool canEdit, canDelete, hasImage;
  final Uint8List? imageBytes;
  static Uint8List? _image(Object? raw) {
    if (raw is! String || raw.length > 1398104) return null;
    try {
      final bytes = base64Decode(raw);
      return bytes.length <= 1024 * 1024 ? bytes : null;
    } on FormatException {
      return null;
    }
  }
}

class BoardComment {
  BoardComment.fromJson(Object? value) : this._(GroupClient.object(value));
  BoardComment._(Map<String, dynamic> data)
    : id = data['id'] as int,
      body = data['body'] as String,
      author = data['author'] as String,
      createdAt = DateTime.parse(data['createdAt'] as String).toLocal(),
      canDelete = data['canDelete'] == true;

  final int id;
  final String body, author;
  final DateTime createdAt;
  final bool canDelete;
}

class BoardDetail {
  BoardDetail.fromJson(Object? value) : this._(GroupClient.object(value));
  BoardDetail._(Map<String, dynamic> data)
    : post = BoardPost.fromJson(data['post']),
      comments = GroupClient.listOf(data['comments'], BoardComment.fromJson);

  final BoardPost post;
  final List<BoardComment> comments;
}

class ClubBoardApi {
  const ClubBoardApi(this.transport, this.clubId);

  final GroupClient transport;
  final int clubId;

  List<String> get _path => ['clubs', '$clubId', 'board'];

  Future<List<BoardPost>> list(BoardCategory category, {int? before}) =>
      transport.request(
        'GET',
        _path,
        (value) => GroupClient.listOf(value, BoardPost.fromJson),
        query: {
          'category': category.code,
          if (before != null) 'before': '$before',
        },
      );

  Future<BoardDetail> detail(int id) =>
      transport.request('GET', [..._path, '$id'], BoardDetail.fromJson);

  Future<BoardDetail> save(
    BoardCategory category,
    String title,
    String body, {
    int? id,
    Uint8List? image,
    bool updateImage = false,
  }) => transport.request(
    id == null ? 'POST' : 'PUT',
    [..._path, if (id != null) '$id'],
    BoardDetail.fromJson,
    body: {
      'category': category.code,
      'title': title,
      'body': body,
      if (updateImage)
        'imageBase64': image == null ? null : base64Encode(image),
    },
  );

  Future<void> remove(int id) =>
      transport.request('DELETE', [..._path, '$id'], (_) {});

  Future<BoardDetail> comment(int id, String body) => transport.request(
    'POST',
    [..._path, '$id', 'comments'],
    BoardDetail.fromJson,
    body: {'body': body},
  );

  Future<BoardDetail> removeComment(int id, int commentId) => transport.request(
    'DELETE',
    [..._path, '$id', 'comments', '$commentId'],
    BoardDetail.fromJson,
  );
}
