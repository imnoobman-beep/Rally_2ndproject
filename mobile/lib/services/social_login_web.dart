import 'dart:js_interop';

@JS('triggerSocialLogin')
external void _triggerSocialLogin(JSString provider, JSFunction callback);

bool startSocialLogin(
  String provider,
  void Function(String, String, String) callback,
) {
  _triggerSocialLogin(
    provider.toJS,
    ((JSString id, JSString name, JSString prov) {
      callback(id.toDart, name.toDart, prov.toDart);
    }).toJS,
  );
  return true;
}
