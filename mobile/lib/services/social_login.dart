import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'auth_service.dart';

const _nativeKey = String.fromEnvironment('RALLY_KAKAO_NATIVE_KEY');
const _naverClientId = String.fromEnvironment('RALLY_NAVER_CLIENT_ID');
// Android OAuth clients authorize the package and signing certificate.
// The SDK needs a Web OAuth client for serverClientId.
const _googleAndroidClientId =
    String.fromEnvironment('RALLY_GOOGLE_ANDROID_CLIENT_ID');
bool _ready = false;
String? _googleClient;
const _naverChannel = MethodChannel('rally/naver_login');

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
  if (!['KAKAO', 'NAVER', 'GOOGLE'].contains(provider) ||
      defaultTargetPlatform != TargetPlatform.android ||
      onNativeResult == null) {
    return false;
  }
  onNativeStart?.call();
  unawaited(provider == 'KAKAO'
      ? _login(onNativeResult)
      : _loginOther(provider, onNativeResult));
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

Future<void> _loginOther(
  String provider,
  void Function(Map<String, dynamic>) result,
) async {
  final label = provider == 'GOOGLE' ? '구글' : '네이버';
  var stage = '서버 로그인 설정 조회';
  try {
    final keys = await AuthService.oauthKeys();
    if (provider == 'GOOGLE') {
      final client = keys['googleAndroid'] ?? '';
      if (client.isEmpty) {
        result({'success': false, 'message': '구글 Android 설정이 서버에 없습니다. 최신 Spring 코드를 배포해 주세요.'});
        return;
      }
      if (_googleAndroidClientId.isNotEmpty &&
          client == _googleAndroidClientId) {
        result({
          'success': false,
          'message': '구글 서버 인증 설정에 Android ID가 들어 있습니다. 웹 OAuth Client ID를 설정해 주세요.',
        });
        return;
      }
      stage = '구글 SDK 초기화';
      if (_googleClient != client) {
        await GoogleSignIn.instance.initialize(serverClientId: client)
            .timeout(const Duration(seconds: 20));
        _googleClient = client;
      }
      stage = '구글 계정 인증';
      final account = await GoogleSignIn.instance.authenticate()
          .timeout(const Duration(minutes: 2));
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        result({'success': false, 'message': '구글 ID 토큰을 발급받지 못했습니다.'});
        return;
      }
      result(await AuthService.loginWithProviderToken('google', {'idToken': token}));
    } else {
      final serverClient = keys['naver'] ?? '';
      if (serverClient.isEmpty) {
        result({'success': false, 'message': '서버의 NAVER_LOGIN_ID 설정이 비어 있습니다.'});
        return;
      }
      if (_naverClientId.isNotEmpty && _naverClientId != serverClient) {
        result({
          'success': false,
          'message': 'APK의 네이버 Client ID와 서버의 NAVER_LOGIN_ID가 일치하지 않습니다.',
        });
        return;
      }
      final client = _naverClientId.isNotEmpty ? _naverClientId : serverClient;
      stage = '네이버 SDK 인증';
      final tokens = await _naverChannel.invokeMapMethod<String, String>(
        'login', {'clientId': client},
      ).timeout(const Duration(seconds: 125));
      if (tokens == null || (tokens['idToken'] ?? '').isEmpty) {
        result({'success': false, 'message': '네이버 ID 토큰을 발급받지 못했습니다.'});
        return;
      }
      result(await AuthService.loginWithProviderToken('naver', tokens));
    }
  } on GoogleSignInException catch (error) {
    final code = error.code.name;
    result({
      'success': false,
      'message': '$stage 실패 ($code). 구글 클라이언트 ID, APK 서명 및 기기 계정을 확인해 주세요.',
    });
  } on PlatformException catch (error) {
    final code = RegExp(r'^[A-Za-z0-9_-]{1,60}$').hasMatch(error.code)
        ? error.code : 'UNKNOWN';
    result({'success': false, 'message': '$stage 실패 ($code).'});
  } on TimeoutException {
    result({'success': false, 'message': '$stage 시간 초과. 다시 시도해 주세요.'});
  } catch (_) {
    result({'success': false, 'message': '$label 로그인 실패 ($stage).'});
  }
}
