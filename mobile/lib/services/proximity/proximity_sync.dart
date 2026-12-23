import 'proximity_api.dart';
import 'proximity_session.dart';

enum ProximityUploadStatus { pending, sending, saved, failed }

class ProximityUpload {
  final ProximityUploadStatus status;
  final int? serverId;
  final String? error;

  const ProximityUpload(this.status, {this.serverId, this.error});
}

/// 앱이 보유한 관측 기록별로 서버 전송 상태를 관리한다.
/// 실패한 기록은 메모리에 남아 동일한 데이터로 재전송할 수 있다.
class ProximitySync {
  final ProximityApi _api;
  final Map<ProximitySession<int>, ProximityUpload> _uploads = {};

  ProximitySync(this._api);

  ProximityUpload stateOf(ProximitySession<int> session) =>
      _uploads[session] ?? const ProximityUpload(ProximityUploadStatus.pending);

  Future<void> upload(
    int observerId,
    ProximitySession<int> session, {
    void Function()? onChanged,
  }) async {
    final status = stateOf(session).status;
    // 이미 전송 중이거나 저장된 관측을 다시 보내지 않는다.
    if (status == ProximityUploadStatus.sending ||
        status == ProximityUploadStatus.saved) {
      return;
    }

    _uploads[session] = const ProximityUpload(ProximityUploadStatus.sending);
    onChanged?.call();

    try {
      final result = await _api.save(observerId, session);
      _uploads[session] = ProximityUpload(
        ProximityUploadStatus.saved,
        serverId: result.id,
      );
    } catch (error) {
      _uploads[session] = ProximityUpload(
        ProximityUploadStatus.failed,
        error: error.toString(),
      );
    }
    onChanged?.call();
  }
}
