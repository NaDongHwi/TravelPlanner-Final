import 'package:flutter/foundation.dart';

/// --dart-define=GOOGLE_MAPS=false 로 빌드하면 안드로이드에서도 기존 지도를 쓴다
const _enabled = bool.fromEnvironment('GOOGLE_MAPS', defaultValue: true);

Future<bool> ensureGoogleMaps() async =>
    _enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// 앱(안드로이드)은 구글 지도 위젯을 그대로 쓰므로 지도 그림 주소가 필요 없다
Future<String?> googleTileUrl() async => null;
