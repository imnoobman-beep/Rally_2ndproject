import 'group_client.dart';
import 'group_venue.dart';

enum ClubMembership {
  none('NONE', '미가입'),
  pending('PENDING', '가입 승인 대기'),
  member('MEMBER', '동호회 회원'),
  rejected('REJECTED', '가입 거절'),
  cancelled('CANCELLED', '가입 신청 취소 또는 탈퇴'),
  owner('OWNER', '동호회 운영자');

  const ClubMembership(this.code, this.label);
  final String code, label;

  static ClubMembership parse(String code) => values.firstWhere(
    (item) => item.code == code,
    orElse: () => throw const FormatException('Unknown membership'),
  );
}

enum ClubEventType {
  regular('REGULAR', '정기모임'),
  casual('CASUAL', '비정기모임'),
  tournament('TOURNAMENT', '자체 대회'),
  exchange('EXCHANGE', '교류전');

  const ClubEventType(this.code, this.label);
  final String code, label;
}

enum ClubCheckInStatus {
  unmarked('UNMARKED', '미기록'),
  present('PRESENT', '출석'),
  absent('ABSENT', '결석');

  const ClubCheckInStatus(this.code, this.label);
  final String code, label;
}

class ClubCheckIn {
  ClubCheckIn.fromJson(Object? value) : this._(GroupClient.object(value));

  ClubCheckIn._(Map<String, dynamic> data)
    : key = data['key'] as String,
      name = data['name'] as String,
      status = ClubCheckInStatus.values.firstWhere(
        (item) => item.code == data['status'],
      );

  final String key, name;
  final ClubCheckInStatus status;
}

class ClubMemberProfile {
  const ClubMemberProfile(
    this.name, {
    this.owner = false,
    this.staff = false,
    this.id,
    this.level,
  });
  factory ClubMemberProfile.fromJson(Object? value) {
    final data = GroupClient.object(value);
    return ClubMemberProfile(
      data['name'] as String,
      owner: data['owner'] == true,
      staff: data['staff'] == true,
      id: data['id'] as int?,
      level: data['level'] as String?,
    );
  }
  final String name;
  final bool owner, staff;
  final int? id;

  /// 급수와 구력을 묶은 문구입니다. 입력하지 않은 회원은 null입니다.
  final String? level;
}

class ClubCommunity {
  const ClubCommunity(
    this.signedIn,
    this.membership,
    this.requests,
    this.notices,
    this.events,
    this.members, {
    this.memberProfiles = const [],
    this.closed = false,
    this.staff = false,
  });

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
        List<String>.from((data as Map)['members'] as List? ?? const []),
        closed: data['closed'] == true,
        staff: data['staff'] == true,
        memberProfiles: GroupClient.listOf(
          data['memberProfiles'] ?? const [],
          ClubMemberProfile.fromJson,
        ),
      );
    }
    throw const FormatException('Invalid community');
  }

  final bool signedIn;
  final ClubMembership membership;

  /// 운영이 종료되면 기록 조회와 정산만 가능합니다.
  final bool closed;
  bool get isOwner => signedIn && membership == ClubMembership.owner;

  /// 운영자를 도와 공지·일정·출석·가입 신청을 처리하는 회원입니다.
  final bool staff;
  bool get canManage => (isOwner || staff) && !closed;

  /// 회비, 모집, 회원 자격, 동호회 정보는 운영자만 다룹니다.
  bool get canOwn => isOwner && !closed;
  bool get canEnter =>
      isOwner || (signedIn && membership == ClubMembership.member);
  final List<MemberRequest> requests;
  final List<ClubNotice> notices;
  final List<ClubEvent> events;
  final List<String> members;
  final List<ClubMemberProfile> memberProfiles;
  List<ClubMemberProfile> get roster => memberProfiles.isNotEmpty
      ? memberProfiles
      : members.map((name) => ClubMemberProfile(name)).toList();
}

class MemberRequest {
  const MemberRequest(this.id, this.name, {this.message, this.level});
  factory MemberRequest.fromJson(Object? data) {
    if (data case {'id': final int id, 'name': final String name}) {
      return MemberRequest(
        id,
        name,
        message: (data as Map)['message'] as String?,
        level: data['level'] as String?,
      );
    }
    throw const FormatException('Invalid member request');
  }
  final int id;
  final String name;
  final String? message, level;
}

class ClubNotice {
  const ClubNotice(
    this.title,
    this.body, {
    this.id,
    this.createdAt,
    this.edited = false,
  });
  factory ClubNotice.fromJson(Object? data) {
    if (data case {'title': final String title, 'body': final String body}) {
      final fields = data as Map;
      return ClubNotice(
        title,
        body,
        id: fields['id'] as int?,
        createdAt: DateTime.tryParse(fields['createdAt'] as String? ?? '')
            ?.toLocal(),
        edited: fields['editedAt'] != null,
      );
    }
    throw const FormatException('Invalid club notice');
  }
  final String title, body;
  final int? id;

  /// 작성 시각을 저장하기 전에 등록된 공지는 null입니다.
  final DateTime? createdAt;
  final bool edited;
}

enum ClubEventStatus {
  upcoming('예정'),
  inProgress('진행 중'),
  ended('종료'),
  unknownEnd('종료 미등록'),
  cancelled('취소');

  const ClubEventStatus(this.label);
  final String label;
}

class ClubEvent {
  const ClubEvent({
    required this.id,
    required this.title,
    required this.startsAt,
    this.endsAt,
    required this.deadline,
    required this.venue,
    required this.attendees,
    required this.attending,
    required this.type,
    this.capacity,
    this.fee = 0,
    this.cancelled = false,
    this.guest = false,
    this.guestRecruitmentId,
    this.participants = const [],
    this.venueInfo,
    this.waitlist = 0,
    this.waitingPosition = 0,
  });

  factory ClubEvent.fromJson(Object? data) {
    if (data case {
      'id': final int id,
      'title': final String title,
      'startsAt': final String startsAt,
      'venue': final String venue,
      'attendees': final int attendees,
      'attending': final bool attending,
    }) {
      final fields = data as Map;
      return ClubEvent(
        id: id,
        title: title,
        startsAt: DateTime.parse(startsAt).toLocal(),
        endsAt: fields['endsAt'] is String
            ? DateTime.parse(fields['endsAt'] as String).toLocal()
            : null,
        deadline: DateTime.parse(fields['deadline'] as String? ?? startsAt)
            .toLocal(),
        venue: venue,
        attendees: attendees,
        attending: attending,
        type: ClubEventType.values.firstWhere(
          (type) => type.code == fields['type'],
          orElse: () => ClubEventType.regular,
        ),
        capacity: fields['capacity'] as int?,
        fee: fields['fee'] as int? ?? 0,
        cancelled: fields['cancelled'] == true,
        guest: fields['guest'] == true,
        guestRecruitmentId: fields['guestRecruitmentId'] as int?,
        venueInfo: GroupVenue.parse(fields['venueInfo']),
        waitlist: fields['waitlist'] as int? ?? 0,
        waitingPosition: fields['waitingPosition'] as int? ?? 0,
        participants: List<String>.from(
          fields['participants'] as List? ?? const [],
        ),
      );
    }
    throw const FormatException('Invalid club event');
  }

  final int id, attendees, fee;
  final int? capacity, guestRecruitmentId;
  final String title, venue;
  final DateTime startsAt, deadline;
  final DateTime? endsAt;
  ClubEventStatus statusAt(DateTime now) {
    if (cancelled) return ClubEventStatus.cancelled;
    if (startsAt.isAfter(now)) return ClubEventStatus.upcoming;
    final end = endsAt;
    if (end == null || !end.isAfter(startsAt)) {
      return ClubEventStatus.unknownEnd;
    }
    return now.isBefore(end)
        ? ClubEventStatus.inProgress
        : ClubEventStatus.ended;
  }

  bool canChangeAttendance(DateTime now) =>
      !cancelled &&
      !guest &&
      startsAt.isAfter(now) &&
      (attending ||
          (deadline.isAfter(now) &&
              (capacity == null || attendees < capacity!)));

  /// 전체 대기 인원과 내 순서입니다. 대기하지 않으면 순서는 0입니다.
  final int waitlist, waitingPosition;
  bool get waiting => waitingPosition > 0;
  bool canChangeWaiting(DateTime now) =>
      !cancelled &&
      !guest &&
      !attending &&
      startsAt.isAfter(now) &&
      (waiting ||
          (deadline.isAfter(now) &&
              capacity != null &&
              attendees >= capacity!));
  bool get hasGuestRecruitment => guestRecruitmentId != null;
  final ClubEventType type;
  final bool attending, guest, cancelled;
  final List<String> participants;
  final GroupVenue? venueInfo;
}

class MyClubEvent {
  const MyClubEvent(this.clubId, this.clubName, this.event);
  factory MyClubEvent.fromJson(Object? data) {
    if (data case {
      'clubId': final int id,
      'clubName': final String name,
      'event': final event,
    }) {
      return MyClubEvent(id, name, ClubEvent.fromJson(event));
    }
    throw const FormatException('Invalid personal event');
  }
  final int clubId;
  final String clubName;
  final ClubEvent event;
}

class ClubCommunityApi {
  const ClubCommunityApi(this.transport, this.clubId);
  final GroupClient transport;
  final int clubId;

  Future<List<ClubCheckIn>> checkIns(int eventId) => transport.request('GET', [
    'clubs',
    '$clubId',
    'events',
    '$eventId',
    'check-ins',
  ], (value) => GroupClient.listOf(value, ClubCheckIn.fromJson));

  Future<List<ClubCheckIn>> recordCheckIn(
    int eventId,
    String key,
    ClubCheckInStatus status,
  ) => transport.request(
    'PUT',
    ['clubs', '$clubId', 'events', '$eventId', 'check-ins', key],
    (value) => GroupClient.listOf(value, ClubCheckIn.fromJson),
    body: {'status': status.code},
  );

  Future<ClubCommunity> view() => _request('GET', ['community']);
  Future<ClubCommunity> join({String message = ''}) =>
      _request('POST', ['memberships'], {'message': message});
  Future<ClubCommunity> leave() => _request('DELETE', ['memberships', 'mine']);
  Future<ClubCommunity> removeMember(int memberId) =>
      _request('DELETE', ['memberships', '$memberId']);
  Future<ClubCommunity> decide(int memberId, bool approved) =>
      _request('PUT', ['memberships', '$memberId'], {'approved': approved});
  Future<ClubCommunity> addNotice(Map<String, Object?> notice) =>
      _request('POST', ['notices'], notice);
  Future<ClubCommunity> editNotice(int id, Map<String, Object?> notice) =>
      _request('PUT', ['notices', '$id'], notice);
  Future<ClubCommunity> removeNotice(int id) =>
      _request('DELETE', ['notices', '$id']);
  Future<ClubCommunity> handOver(int memberId) =>
      _request('PUT', ['owner'], {'memberId': memberId});
  Future<ClubCommunity> close() => _request('DELETE', const []);
  Future<ClubCommunity> addEvent(Map<String, Object?> event) =>
      _request('POST', ['events'], event);
  Future<ClubCommunity> editEvent(int eventId, Map<String, Object?> event) =>
      _request('PUT', ['events', '$eventId'], event);
  Future<ClubCommunity> cancelEvent(int eventId) =>
      _request('DELETE', ['events', '$eventId']);
  Future<ClubCommunity> attend(int eventId, bool attending) => _request(
    'PUT',
    ['events', '$eventId', 'attendance'],
    {'attending': attending},
  );

  Future<ClubCommunity> waitFor(int eventId, bool waiting) =>
      _request('PUT', ['events', '$eventId', 'waitlist'], {'waiting': waiting});
  Future<ClubCommunity> appoint(int memberId, bool staff) =>
      _request('PUT', ['memberships', '$memberId', 'staff'], {'staff': staff});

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
