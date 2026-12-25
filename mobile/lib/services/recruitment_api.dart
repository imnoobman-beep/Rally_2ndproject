import 'package:http/http.dart' as http;

import 'group_client.dart';
import 'group_venue.dart';

enum RecruitmentType {
  member('MEMBER', '동호회원'),
  partner('PARTNER', '파트너'),
  guest('GUEST', '게스트'),
  pickup('PICKUP', '번개모임');

  const RecruitmentType(this.code, this.label);

  final String code;
  final String label;

  static RecruitmentType parse(String code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    throw const FormatException('Unknown recruitment type');
  }
}

enum RecruitmentState {
  open('모집 중'),
  full('정원 충족'),
  closed('모집 마감'),
  expired('기간 만료'),
  cancelled('모집 취소'),
  deleted('삭제된 모집'),
  unavailable('신청 불가');

  const RecruitmentState(this.label);
  final String label;
}

const recruitmentFormats = {
  '': '미지정',
  'SINGLES': '단식',
  'DOUBLES': '복식',
  'MIXED_DOUBLES': '혼합 복식',
};
const recruitmentCourts = {'': '미지정', 'BOOKED': '확보', 'UNCONFIRMED': '미확정'};

class Recruitment {
  const Recruitment({
    required this.id,
    required this.title,
    required this.type,
    required this.startsAt,
    required this.location,
    required this.capacity,
    required this.description,
    DateTime? deadline,
    this.approved = 0,
    this.fee = 0,
    this.clubId,
    this.eventId,
    this.author,
    this.clubName,
    this.state = RecruitmentState.open,
    this.lifecycle = 'ACTIVE',
    this.format = '',
    this.courtStatus = '',
    this.minimum,
    this.venueInfo,
  }) : deadline = deadline ?? startsAt;

  factory Recruitment.fromJson(Object? value) {
    if (value case {
      'id': final int id,
      'title': final String title,
      'type': final String type,
      'startsAt': final String startsAt,
      'location': final String location,
      'capacity': final int capacity,
      'description': final String description,
    }) {
      final fields = value as Map;
      return Recruitment(
        id: id,
        title: title,
        type: RecruitmentType.parse(type),
        startsAt: DateTime.parse(startsAt).toLocal(),
        location: location,
        capacity: capacity,
        description: description,
        deadline: DateTime.tryParse(fields['deadline'] as String? ?? '')
            ?.toLocal(),
        approved: fields['approved'] as int? ?? 0,
        fee: fields['fee'] as int? ?? 0,
        clubId: fields['clubId'] as int?,
        eventId: fields['eventId'] as int?,
        author: fields['author'] as String?,
        clubName: fields['clubName'] as String?,
        state: RecruitmentState.values.firstWhere(
          (state) => state.name.toUpperCase() == fields['state'],
          orElse: () => RecruitmentState.open,
        ),
        lifecycle: fields['lifecycle'] as String? ?? 'ACTIVE',
        format: fields['format'] as String? ?? '',
        courtStatus: fields['courtStatus'] as String? ?? '',
        minimum: fields['minimum'] as int?,
        venueInfo: GroupVenue.parse(fields['venueInfo']),
      );
    }
    throw const FormatException('Invalid recruitment response');
  }

  final int id;
  final String title;
  final RecruitmentType type;
  final DateTime startsAt;
  final String location;
  final int capacity;
  final String description;
  final DateTime deadline;
  final int approved, fee;
  final int? clubId, eventId, minimum;
  final String? author, clubName;
  final RecruitmentState state;
  final String lifecycle, format, courtStatus;
  final GroupVenue? venueInfo;
}

enum ApplicationStatus {
  pending('PENDING', '승인 대기'),
  approved('APPROVED', '참가 확정'),
  rejected('REJECTED', '신청 거절'),
  cancelled('CANCELLED', '신청 취소');

  const ApplicationStatus(this.code, this.label);
  final String code;
  final String label;

  static ApplicationStatus parse(String code) {
    for (final status in values) {
      if (status.code == code) return status;
    }
    throw const FormatException('Unknown application status');
  }
}

class RecruitmentActivity {
  const RecruitmentActivity({
    required this.post,
    required this.owner,
    required this.open,
    required this.remaining,
    required this.myStatus,
    required this.canApply,
    required this.canCancel,
    required this.applicants,
    this.canTalk = false,
  });

  factory RecruitmentActivity.fromJson(Object? value) {
    if (value case {
      'post': final post,
      'owner': final bool owner,
      'open': final bool open,
      'remaining': final int remaining,
      'myStatus': final String? status,
      'canApply': final bool canApply,
      'canCancel': final bool canCancel,
      'applicants': final applicants,
    }) {
      return RecruitmentActivity(
        post: Recruitment.fromJson(post),
        owner: owner,
        open: open,
        remaining: remaining,
        myStatus: status == null ? null : ApplicationStatus.parse(status),
        canApply: canApply,
        canCancel: canCancel,
        applicants: GroupClient.listOf(
          applicants,
          RecruitmentApplicant.fromJson,
        ),
        canTalk: (value as Map)['canTalk'] == true,
      );
    }
    throw const FormatException('Invalid recruitment activity');
  }

  final Recruitment post;
  final bool owner;
  final bool open;
  final int remaining;
  final ApplicationStatus? myStatus;
  final bool canApply;
  final bool canCancel;
  final List<RecruitmentApplicant> applicants;

  /// 작성자와 확정된 참가자가 서로 대화할 수 있는지 여부입니다.
  final bool canTalk;
}

class RecruitmentApplicant {
  const RecruitmentApplicant(
    this.id,
    this.name,
    this.status, {
    this.message,
    this.level,
  });

  factory RecruitmentApplicant.fromJson(Object? value) {
    if (value case {
      'id': final int id,
      'name': final String name,
      'status': final String status,
    }) {
      return RecruitmentApplicant(
        id,
        name,
        ApplicationStatus.parse(status),
        message: (value as Map)['message'] as String?,
        level: value['level'] as String?,
      );
    }
    throw const FormatException('Invalid recruitment applicant');
  }

  final int id;
  final String name;
  final String? message, level;
  final ApplicationStatus status;
}

class RecruitmentApi {
  const RecruitmentApi({this.client, this.baseUrl});

  final http.Client? client;
  final String? baseUrl;

  /// True when browsing without an account; the server only answers public reads.
  bool get guest => false;
  GroupClient get transport => GroupClient(client: client, baseUrl: baseUrl);
  static const _resource = 'recruitments';

  Future<List<Recruitment>> list() => transport.request('GET', [
    _resource,
  ], (data) => GroupClient.listOf(data, Recruitment.fromJson));

  Future<RecruitmentActivity> activity(int id) => transport.request('GET', [
    _resource,
    '$id',
    'activity',
  ], RecruitmentActivity.fromJson);

  Future<List<RecruitmentActivity>> mine() => transport.request('GET', [
    _resource,
    'mine',
  ], (value) => GroupClient.listOf(value, RecruitmentActivity.fromJson));

  Future<Recruitment> create({
    required String title,
    required RecruitmentType type,
    required DateTime startsAt,
    required String location,
    required int capacity,
    required String description,
    int? clubId,
    int? eventId,
    DateTime? deadline,
    int fee = 0,
    String format = '',
    String courtStatus = '',
    int? minimum,
    int? id,
    GroupVenue? venueInfo,
  }) => transport.request(
    id == null ? 'POST' : 'PUT',
    [_resource, if (id != null) '$id'],
    Recruitment.fromJson,
    expectedStatus: id == null ? 201 : 200,
    body: {
      'title': title,
      'type': type.code,
      'startsAt': startsAt.toUtc().toIso8601String(),
      'location': location,
      'venueInfo': venueInfo?.toJson(),
      'capacity': capacity,
      'description': description,
      'clubId': ?clubId,
      'eventId': ?eventId,
      'deadline': ?deadline?.toUtc().toIso8601String(),
      'fee': fee,
      'format': format,
      'courtStatus': courtStatus,
      'minimum': ?minimum,
    },
  );

  Future<Recruitment> changeState(int id, String lifecycle) =>
      transport.request(
        'PUT',
        [_resource, '$id', 'state'],
        Recruitment.fromJson,
        body: {'lifecycle': lifecycle},
      );

  Future<Recruitment> delete(int id) =>
      transport.request('DELETE', [_resource, '$id'], Recruitment.fromJson);

  Future<RecruitmentActivity> apply(int id, {String message = ''}) =>
      transport.request(
        'POST',
        [_resource, '$id', 'applications'],
        RecruitmentActivity.fromJson,
        body: {'message': message},
      );

  Future<RecruitmentActivity> cancel(int id) => transport.request('DELETE', [
    _resource,
    '$id',
    'applications',
    'mine',
  ], RecruitmentActivity.fromJson);

  Future<RecruitmentActivity> decide(
    int id,
    int applicantId,
    ApplicationStatus status,
  ) => transport.request(
    'PUT',
    [_resource, '$id', 'applications', '$applicantId'],
    RecruitmentActivity.fromJson,
    body: {'status': status.code},
  );
}
