import 'group_client.dart';

class TalkMessage {
  TalkMessage.fromJson(Object? value) : this._(GroupClient.object(value));
  TalkMessage._(Map<String, dynamic> data)
    : id = data['id'] as int,
      author = data['author'] as String,
      body = data['body'] as String,
      createdAt = DateTime.parse(data['createdAt'] as String).toLocal(),
      mine = data['mine'] == true;

  final int id;
  final String author, body;
  final DateTime createdAt;
  final bool mine;
}

class RecruitmentTalk {
  RecruitmentTalk.fromJson(Object? value) : this._(GroupClient.object(value));
  RecruitmentTalk._(Map<String, dynamic> data)
    : participants = List<String>.from(data['participants'] as List),
      messages = GroupClient.listOf(data['messages'], TalkMessage.fromJson),
      canWrite = data['canWrite'] == true;

  /// 서버가 한 번에 보내는 메시지 수입니다.
  static const pageSize = 50;
  final List<String> participants;
  final List<TalkMessage> messages;
  final bool canWrite;
}

/// 모집 작성자와 확정된 참가자만 이용하는 대화입니다.
class RecruitmentTalkApi {
  const RecruitmentTalkApi(this.transport, this.recruitmentId);
  final GroupClient transport;
  final int recruitmentId;

  List<String> get _path => ['recruitments', '$recruitmentId', 'talk'];

  Future<RecruitmentTalk> view({int? before}) => transport.request(
    'GET',
    _path,
    RecruitmentTalk.fromJson,
    query: {if (before != null) 'before': '$before'},
  );

  Future<RecruitmentTalk> write(String body) => transport.request(
    'POST',
    _path,
    RecruitmentTalk.fromJson,
    body: {'body': body},
  );

  Future<RecruitmentTalk> remove(int messageId) => transport.request('DELETE', [
    ..._path,
    '$messageId',
  ], RecruitmentTalk.fromJson);
}
