import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// 웹용 구글 지도 키 (빌드할 때 --dart-define=MAPS_WEB_KEY=... 로 넣는다. 코드·깃허브에는 남지 않는다)
const _key = String.fromEnvironment('MAPS_WEB_KEY');
Future<bool>? _loading;

/// 웹: 구글 지도 스크립트(Maps JavaScript API)를 불러온다. 키가 없거나 실패하면 false
Future<bool> ensureGoogleMaps() {
  if (_key.isEmpty) return Future.value(false);
  return _loading ??= _load();
}

Future<bool> _load() {
  final done = Completer<bool>();
  final script = web.HTMLScriptElement()
    ..src = 'https://maps.googleapis.com/maps/api/js?key=$_key&language=ko&region=JP'
    ..async = true;
  script.onload = ((web.Event _) {
    if (!done.isCompleted) done.complete(true);
  }).toJS;
  script.onerror = ((web.Event _) {
    if (!done.isCompleted) done.complete(false);
  }).toJS;
  web.document.head?.append(script);
  return done.future.timeout(
    const Duration(seconds: 10),
    onTimeout: () {
      _loading = null; // 다음에 다시 시도
      return false;
    },
  );
}

/// 구글 지도 위젯을 그대로 쓰므로 따로 지도 그림 주소는 쓰지 않는다
Future<String?> googleTileUrl() async => null;
