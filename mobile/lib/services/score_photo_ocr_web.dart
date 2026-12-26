import 'dart:async';
import 'dart:js_interop';

import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

import 'score_photo_reader.dart';

const _library = 'https://cdn.jsdelivr.net/npm/tesseract.js@6.0.1/dist';
Future<void>? _loading;

@JS('Tesseract.createWorker')
external JSPromise<_OcrWorker> _createWorker(
  JSString language,
  JSNumber engine,
  _OcrOptions options,
);

extension type _OcrOptions._(JSObject _) implements JSObject {
  external _OcrOptions({
    required JSString workerPath,
    required JSFunction errorHandler,
  });
}

extension type _OcrWorker._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> setParameters(JSObject parameters);
  external JSPromise<_OcrResult> recognize(JSUint8Array image);
  external JSPromise<JSAny?> terminate();
}

extension type _OcrResult._(JSObject _) implements JSObject {
  external _OcrData get data;
}

extension type _OcrData._(JSObject _) implements JSObject {
  external JSString get text;
}

Future<void> _load() async {
  final ready = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = '$_library/tesseract.min.js'
    ..crossOrigin = 'anonymous'
    ..integrity = 'sha384-r1ru3tcf6FhnCFR4B7pIFG+BhFF9LlFtz/P1y4pblWn3AGs9y3lBx5SKLNf4+rED'
    ..async = true;
  script.onload = ((web.Event _) {
    if (!ready.isCompleted) ready.complete();
  }).toJS;
  script.onerror = ((web.Event _) {
    if (!ready.isCompleted) {
      ready.completeError(StateError('OCR library unavailable'));
    }
  }).toJS;
  web.document.head!.appendChild(script);
  try {
    await ready.future.timeout(const Duration(seconds: 20));
  } catch (_) {
    script.remove();
    _loading = null;
    rethrow;
  }
}

Future<ScorePhotoScan> recognizeScorePhoto(XFile image) async {
  await (_loading ??= _load());
  final workerError = Completer<ScorePhotoScan>();
  final workerFuture = _createWorker(
    'eng'.toJS,
    1.toJS,
    _OcrOptions(
      workerPath: '$_library/worker.min.js'.toJS,
      errorHandler: ((JSAny? _) {
        if (!workerError.isCompleted) {
          workerError.completeError(StateError('OCR worker failed'));
        }
      }).toJS,
    ),
  ).toDart;
  _OcrWorker? worker;
  try {
    return await Future.any([
      workerError.future,
      () async {
        final active = await workerFuture;
        worker = active;
        return scanScorePhoto(await image.readAsBytes(), (
          photo, {
          required digitsOnly,
        }) async {
          if (digitsOnly) {
            await active
                .setParameters(
                  {
                        'tessedit_char_whitelist': '0123456789',
                        'tessedit_pageseg_mode': '7',
                        'user_defined_dpi': '300',
                      }.jsify()
                      as JSObject,
                )
                .toDart;
          }
          final result = await active.recognize(photo.toJS).toDart;
          return result.data.text.toDart;
        });
      }(),
    ]).timeout(const Duration(seconds: 60));
  } finally {
    if (worker case final active?) {
      unawaited(
        active.terminate().toDart.then<void>((_) {}, onError: (Object _) {}),
      );
    } else {
      unawaited(
        workerFuture
            .then<void>((active) async {
              await active.terminate().toDart;
            }, onError: (Object _) {})
            .catchError((Object _) {}),
      );
    }
  }
}
