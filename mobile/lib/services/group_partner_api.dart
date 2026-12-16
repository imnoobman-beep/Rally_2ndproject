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
      partner = data['partner'] as String;

  final Recruitment post;
  final String partner;
}

class PartnerHome {
  PartnerHome.fromJson(Object? value) : this._(GroupClient.object(value));
  PartnerHome._(Map<String, dynamic> data)
    : preference = PartnerPreference.fromJson(data['preference']),
      suggestions = GroupClient.listOf(
        data['suggestions'],
        PartnerSuggestion.fromJson,
      ),
      matches = GroupClient.listOf(data['matches'], PartnerMatch.fromJson);

  final PartnerPreference preference;
  final List<PartnerSuggestion> suggestions;
  final List<PartnerMatch> matches;
}

class GroupPartnerApi {
  const GroupPartnerApi(this.transport);
  final GroupClient transport;

  Future<PartnerHome> view() =>
      transport.request('GET', ['partners'], PartnerHome.fromJson);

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
