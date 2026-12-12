import 'package:http/http.dart' as http;

import 'group_client.dart';

enum RecruitmentType {
  partner('PARTNER', '복식 파트너'),
  guest('GUEST', '게스트'),
  pickup('PICKUP', '번개');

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

class Recruitment {
  const Recruitment({
    required this.id,
    required this.title,
    required this.type,
    required this.startsAt,
    required this.location,
    required this.capacity,
    required this.description,
  });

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
      return Recruitment(
        id: id,
        title: title,
        type: RecruitmentType.parse(type),
        startsAt: DateTime.parse(startsAt).toLocal(),
        location: location,
        capacity: capacity,
        description: description,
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
}

class RecruitmentApplicant {
  const RecruitmentApplicant(this.id, this.name, this.status);

  factory RecruitmentApplicant.fromJson(Object? value) {
    if (value case {
      'id': final int id,
      'name': final String name,
      'status': final String status,
    }) {
      return RecruitmentApplicant(id, name, ApplicationStatus.parse(status));
    }
    throw const FormatException('Invalid recruitment applicant');
  }

  final int id;
  final String name;
  final ApplicationStatus status;
}

class RecruitmentApi {
  const RecruitmentApi({this.client, this.baseUrl, this.demoActor});

  final http.Client? client;
  final String? baseUrl;
  final String? demoActor;
  GroupClient get transport =>
      GroupClient(client: client, baseUrl: baseUrl, demoActor: demoActor);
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
  }) => transport.request(
    'POST',
    [_resource],
    Recruitment.fromJson,
    expectedStatus: 201,
    body: {
      'title': title,
      'type': type.code,
      'startsAt': startsAt.toUtc().toIso8601String(),
      'location': location,
      'capacity': capacity,
      'description': description,
      if (clubId != null) 'clubId': clubId,
    },
  );

  Future<RecruitmentActivity> apply(int id) => transport.request('POST', [
    _resource,
    '$id',
    'applications',
  ], RecruitmentActivity.fromJson);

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
