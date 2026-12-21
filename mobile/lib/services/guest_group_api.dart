import 'group_client.dart';
import 'recruitment_api.dart';

class GuestGroupApi extends RecruitmentApi {
  const GuestGroupApi();

  @override
  GroupClient get transport {
    const demo = String.fromEnvironment('RALLY_GROUP_DEMO_ACTOR');
    return demo == 'host' || demo == 'guest'
        ? const GroupClient()
        : const _OfflineGroups();
  }
}

class _OfflineGroups extends GroupClient {
  const _OfflineGroups();

  @override
  Future<T> request<T>(
    String method,
    List<String> path,
    T Function(Object?) parse, {
    Map<String, Object?>? body,
    Map<String, String>? query,
    int expectedStatus = 200,
  }) async {
    if (method == 'GET' && !path.contains('mine') && !path.contains('my')) {
      try {
        return parse(const []);
      } on FormatException {
        // A member-only detail view needs an account.
      }
    }
    throw const GroupRequestException('로그인 후 이용할 수 있어요.', statusCode: 401);
  }
}
