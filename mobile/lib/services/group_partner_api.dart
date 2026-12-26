import 'activity_link_api.dart';
import 'group_client.dart';
import 'recruitment_api.dart';

class PartnerPreference {
  const PartnerPreference(this.location, this.format, this.period);

  factory PartnerPreference.fromJson(Object? value) {
    final data = GroupClient.object(value);
    return PartnerPreference(
      data['location'] as String,
      data['format'] as String,
      data['period'] as String,
    );
  }

  final String location, format, period;
}

class PartnerSuggestion {
  PartnerSuggestion.fromJson(Object? value) : this._(GroupClient.object(value));
  PartnerSuggestion._(Map<String, dynamic> data)
    : post = Recruitment.fromJson(data['post']),
      reasons = List<String>.from(data['reasons'] as List);

  final Recruitment post;
  final List<String> reasons;
}

class PartnerMatch {
  PartnerMatch.fromJson(Object? value) : this._(GroupClient.object(value));
  PartnerMatch._(Map<String, dynamic> data)
    : post = Recruitment.fromJson(data['post']),
      partner = data['partner'] as String,
      daysTogether = data['daysTogether'] as int? ?? 0,
      record = data['record'] == null
          ? null
          : Companion.fromJson(data['record']);

  final Recruitment post;
  final String partner;

  /// 블루투스로 함께 활동한 기록이 있는 날 수.
  final int daysTogether;

  /// 급수와 함께한 경기 기록.
  final Companion? record;
}

class PartnerHome {
  PartnerHome.fromJson(Object? value) : this._(GroupClient.object(value));
  PartnerHome._(Map<String, dynamic> data)
    : preference = PartnerPreference.fromJson(data['preference']),
      suggestions = GroupClient.listOf(
        data['suggestions'],
        PartnerSuggestion.fromJson,
      ),
      matches = GroupClient.listOf(data['matches'], PartnerMatch.fromJson),
      companions = GroupClient.listOf(
        data['companions'] ?? const [],
        Companion.fromJson,
      );

  final PartnerPreference preference;
  final List<PartnerSuggestion> suggestions;
  final List<PartnerMatch> matches;

  /// 자주, 최근에 함께 운동한 회원 순서입니다.
  final List<Companion> companions;
}

class GroupPartnerApi {
  const GroupPartnerApi(this.transport);
  final GroupClient transport;

  Future<PartnerHome> view() =>
      transport.request('GET', ['partners'], PartnerHome.fromJson);

  /// 이전 파트너에게 새 모집을 알립니다. 참가는 상대가 직접 신청합니다.
  Future<void> invite(int previousId, int recruitmentId) =>
      transport.request<void>(
        'POST',
        ['partners', 'matches', '$previousId', 'invite'],
        (_) {},
        body: {'recruitmentId': recruitmentId},
      );

  /// 함께 운동한 기록이 있는 회원에게 새 모집을 알립니다.
  Future<void> inviteCompanion(String key, int recruitmentId) =>
      transport.request<void>(
        'POST',
        ['partners', 'companions', key, 'invite'],
        (_) {},
        body: {'recruitmentId': recruitmentId},
      );

  Future<PartnerHome> save(PartnerPreference preference) => transport.request(
    'PUT',
    ['partners', 'preference'],
    PartnerHome.fromJson,
    body: {
      'location': preference.location,
      'format': preference.format,
      'period': preference.period,
    },
  );
}
