import 'club_api.dart';
import 'group_client.dart';
import 'recruitment_api.dart';

enum FavoriteTarget {
  club('CLUB', '동호회'),
  recruitment('RECRUITMENT', '모집 글');

  const FavoriteTarget(this.code, this.label);
  final String code, label;
}

class GroupFavorites {
  GroupFavorites.fromJson(Object? value) : this._(GroupClient.object(value));
  GroupFavorites._(Map<String, dynamic> data)
    : clubs = GroupClient.listOf(data['clubs'], Club.fromJson),
      recruitments = GroupClient.listOf(
        data['recruitments'],
        Recruitment.fromJson,
      );

  final List<Club> clubs;
  final List<Recruitment> recruitments;
}

class GroupAlert {
  GroupAlert.fromJson(Object? value) : this._(GroupClient.object(value));
  GroupAlert._(Map<String, dynamic> data)
    : id = data['id'] as int,
      kind = data['kind'] as String,
      title = data['title'] as String,
      clubId = data['clubId'] as int?,
      recruitmentId = data['recruitmentId'] as int?,
      createdAt = DateTime.parse(data['createdAt'] as String).toLocal(),
      read = data['read'] == true;

  final int id;
  final int? clubId, recruitmentId;
  final String kind, title;
  final DateTime createdAt;
  final bool read;
}

class GroupPersonalApi {
  const GroupPersonalApi(this.transport);
  final GroupClient transport;

  Future<GroupFavorites> favorites() =>
      transport.request('GET', ['mine', 'favorites'], GroupFavorites.fromJson);

  Future<bool?> favorite(FavoriteTarget target, int id) =>
      transport.request('GET', _favorite(target, id), (value) {
        final data = GroupClient.object(value);
        return data['signedIn'] == true ? data['saved'] == true : null;
      });

  Future<bool> save(FavoriteTarget target, int id, bool saved) =>
      transport.request(
        'PUT',
        _favorite(target, id),
        (value) => GroupClient.object(value)['saved'] == true,
        body: {'saved': saved},
      );

  List<String> _favorite(FavoriteTarget target, int id) => [
    'mine',
    'favorites',
    target.code,
    '$id',
  ];

  Future<List<GroupAlert>> alerts({int? before}) => transport.request(
    'GET',
    ['mine', 'alerts'],
    (value) => GroupClient.listOf(value, GroupAlert.fromJson),
    query: {if (before != null) 'before': '$before'},
  );

  Future<int> unread() => transport.request('GET', [
    'mine',
    'alerts',
    'unread',
  ], (value) => GroupClient.object(value)['count'] as int);

  Future<void> read([int? id]) => transport.request('PUT', [
    'mine',
    'alerts',
    if (id != null) '$id',
    'read',
  ], (_) {});
}
