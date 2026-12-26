import 'package:http/http.dart' as http;

import 'group_client.dart';
import 'recruitment_api.dart';

// 로그인 쿠키를 보내지 않도록 회원용 sessionClient와 분리합니다.
final _publicClient = http.Client();

/// 게스트는 공개 목록과 공개 상세만 볼 수 있습니다.
class GuestGroupApi extends RecruitmentApi {
  const GuestGroupApi({super.client, super.baseUrl});

  @override
  bool get guest => true;

  @override
  GroupClient get transport =>
      _PublicGroups(client: client ?? _publicClient, baseUrl: baseUrl);
}

class _PublicGroups extends GroupClient {
  const _PublicGroups({super.client, super.baseUrl});

  static bool _public(String method, List<String> path) =>
      method == 'GET' &&
      switch (path) {
        ['clubs' || 'recruitments', 'mine', ...] => false,
        ['clubs' || 'recruitments'] ||
        ['clubs' || 'recruitments', _] ||
        ['clubs', _, 'community'] ||
        ['recruitments', _, 'activity'] ||
        // 비로그인 상태로 응답해 관심 버튼을 숨깁니다.
        ['mine', 'favorites', _, _] ||
        ['venues'] => true,
        _ => false,
      };

  @override
  Future<T> request<T>(
    String method,
    List<String> path,
    T Function(Object?) parse, {
    Map<String, Object?>? body,
    Map<String, String>? query,
    int expectedStatus = 200,
  }) async {
    if (!_public(method, path)) {
      throw const GroupRequestException('로그인 후 이용할 수 있어요.', statusCode: 401);
    }
    return super.request(
      method,
      path,
      parse,
      body: body,
      query: query,
      expectedStatus: expectedStatus,
    );
  }
}
