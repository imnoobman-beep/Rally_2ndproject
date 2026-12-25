import 'group_client.dart';

/// 회원 테이블에 저장하는 급수와 배드민턴 시작 연도입니다. 모두 선택 항목입니다.
class MemberLevel {
  const MemberLevel({this.localGrade, this.nationalGrade, this.playingSince});

  factory MemberLevel.fromJson(Object? value) {
    final data = GroupClient.object(value);
    return MemberLevel(
      localGrade: data['localGrade'] as String?,
      nationalGrade: data['nationalGrade'] as String?,
      playingSince: data['playingSince'] as int?,
    );
  }

  static const unset = '미설정';

  /// 마이페이지 입력값에서 읽습니다. 고르지 않은 항목은 비워 둡니다.
  factory MemberLevel.fromProfile(Map<String, dynamic> profile) {
    String? choice(String key) {
      final value = (profile[key] ?? '').toString().trim();
      return value.isEmpty || value == unset ? null : value;
    }

    return MemberLevel(
      localGrade: choice('localGrade'),
      nationalGrade: choice('nationalGrade'),
      playingSince: int.tryParse(choice('playingSince') ?? ''),
    );
  }

  final String? localGrade, nationalGrade;
  final int? playingSince;

  bool get isEmpty =>
      localGrade == null && nationalGrade == null && playingSince == null;

  bool sameAs(MemberLevel other) =>
      localGrade == other.localGrade &&
      nationalGrade == other.nationalGrade &&
      playingSince == other.playingSince;

  Map<String, dynamic> toProfile() => {
    'localGrade': localGrade ?? '',
    'nationalGrade': nationalGrade ?? unset,
    'playingSince': playingSince?.toString() ?? unset,
  };
}

class MemberLevelApi {
  const MemberLevelApi([this.transport = const GroupClient()]);
  final GroupClient transport;
  static const _path = ['mine', 'level'];

  Future<MemberLevel> view() =>
      transport.request('GET', _path, MemberLevel.fromJson);

  Future<MemberLevel> save(MemberLevel level) => transport.request(
    'PUT',
    _path,
    MemberLevel.fromJson,
    body: {
      'localGrade': level.localGrade,
      'nationalGrade': level.nationalGrade,
      'playingSince': level.playingSince,
    },
  );
}
