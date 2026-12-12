import 'group_client.dart';

enum ClubMembership {
  none('NONE', '미가입'),
  pending('PENDING', '가입 승인 대기'),
  member('MEMBER', '동호회 회원'),
  rejected('REJECTED', '가입 거절'),
  owner('OWNER', '동호회 운영자');

  const ClubMembership(this.code, this.label);
  final String code;
  final String label;

  static ClubMembership parse(String code) {
    for (final membership in values) {
      if (membership.code == code) return membership;
    }
    throw const FormatException('Unknown membership');
  }
}

class ClubCommunity {
  const ClubCommunity(
    this.signedIn,
    this.membership,
    this.requests,
    this.notices,
    this.events,
  );

  factory ClubCommunity.fromJson(Object? data) {
    if (data case {
      'signedIn': final bool signedIn,
      'membership': final String membership,
      'requests': final requests,
      'notices': final notices,
      'events': final events,
    }) {
      return ClubCommunity(
        signedIn,
        ClubMembership.parse(membership),
        GroupClient.listOf(requests, MemberRequest.fromJson),
        GroupClient.listOf(notices, ClubNotice.fromJson),
        GroupClient.listOf(events, ClubEvent.fromJson),
      );
    }
    throw const FormatException('Invalid community');
  }

  final bool signedIn;
  final ClubMembership membership;
  final List<MemberRequest> requests;
  final List<ClubNotice> notices;
  final List<ClubEvent> events;
}

class MemberRequest {
  const MemberRequest(this.id, this.name);
  factory MemberRequest.fromJson(Object? data) {
    if (data case {'id': final int id, 'name': final String name}) {
      return MemberRequest(id, name);
    }
    throw const FormatException('Invalid member request');
  }
  final int id;
  final String name;
}

class ClubNotice {
  const ClubNotice(this.title, this.body);
  factory ClubNotice.fromJson(Object? data) {
    if (data case {'title': final String title, 'body': final String body}) {
      return ClubNotice(title, body);
    }
    throw const FormatException('Invalid club notice');
  }
  final String title;
  final String body;
}

class ClubEvent {
  const ClubEvent(
    this.id,
    this.title,
    this.startsAt,
    this.venue,
    this.attendees,
    this.attending,
  );
  factory ClubEvent.fromJson(Object? data) {
    if (data case {
      'id': final int id,
      'title': final String title,
      'startsAt': final String startsAt,
      'venue': final String venue,
      'attendees': final int attendees,
      'attending': final bool attending,
    }) {
      return ClubEvent(
        id,
        title,
        DateTime.parse(startsAt).toLocal(),
        venue,
        attendees,
        attending,
      );
    }
    throw const FormatException('Invalid club event');
  }

  final int id;
  final String title;
  final DateTime startsAt;
  final String venue;
  final int attendees;
  final bool attending;
}

class ClubCommunityApi {
  const ClubCommunityApi(this.transport, this.clubId);

  final GroupClient transport;
  final int clubId;

  Future<ClubCommunity> view() => _request('GET', ['community']);
  Future<ClubCommunity> join() => _request('POST', ['memberships']);
  Future<ClubCommunity> leave() => _request('DELETE', ['memberships', 'mine']);
  Future<ClubCommunity> decide(int memberId, bool approved) =>
      _request('PUT', ['memberships', '$memberId'], {'approved': approved});
  Future<ClubCommunity> addNotice(Map<String, Object?> notice) =>
      _request('POST', ['notices'], notice);
  Future<ClubCommunity> addEvent(Map<String, Object?> event) =>
      _request('POST', ['events'], event);
  Future<ClubCommunity> attend(int eventId, bool attending) => _request(
    'PUT',
    ['events', '$eventId', 'attendance'],
    {'attending': attending},
  );

  Future<ClubCommunity> _request(
    String method,
    List<String> path, [
    Map<String, Object?>? body,
  ]) => transport.request(
    method,
    ['clubs', '$clubId', ...path],
    ClubCommunity.fromJson,
    body: body,
  );
}
