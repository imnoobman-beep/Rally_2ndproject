import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';

import 'auth_service.dart';

const _nativeKey = String.fromEnvironment('RALLY_KAKAO_NATIVE_KEY');
bool _ready = false;

/// This function is Android-only; the web keeps its separate implementation.
Future<void> initializeSocialLogin() async {
  if (defaultTargetPlatform != TargetPlatform.android || _nativeKey.isEmpty) {
    return;
  }
  try {
    await KakaoSdk.init(nativeAppKey: _nativeKey);
    _ready = true;
  } catch (_) {
    // Do not prevent regular sign-in if the optional Kakao SDK cannot initialize.
    _ready = false;
  }
}

bool startSocialLogin(
  String provider,
  void Function(String, String, String) callback, {
  void Function()? onNativeStart,
  void Function(Map<String, dynamic>)? onNativeResult,
}) {
  if (provider != 'KAKAO' ||
      defaultTargetPlatform != TargetPlatform.android ||
      onNativeResult == null) {
    return false;
  }
  onNativeStart?.call();
  unawaited(_login(onNativeResult));
  return true;
}

Future<void> _login(void Function(Map<String, dynamic>) result) async {
  if (!_ready) {
    result({
      'success': false,
      'message': 'Android 카카오 앱 키 설정을 확인해 주세요.',
    });
    return;
  }

  try {
    OAuthToken token;
    if (await isKakaoTalkInstalled()) {
      try {
        token = await UserApi.instance.loginWithKakaoTalk();
      } on PlatformException catch (error) {
        if (error.code == 'CANCELED') {
          result({'success': false, 'message': '카카오 로그인을 취소했습니다.'});
          return;
        }
        token = await UserApi.instance.loginWithKakaoAccount();
      } catch (_) {
        token = await UserApi.instance.loginWithKakaoAccount();
      }
    } else {
      token = await UserApi.instance.loginWithKakaoAccount();
    }
    result(await AuthService.loginWithKakaoToken(token.accessToken));
  } catch (_) {
    // Never log OAuth tokens or account information.
    result({'success': false, 'message': '카카오 인증에 실패했습니다. Android 등록 및 키 해시를 확인해 주세요.'});
  }
}
