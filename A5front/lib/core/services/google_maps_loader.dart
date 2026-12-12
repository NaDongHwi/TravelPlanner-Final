// 구글 지도를 쓸 수 있는지 확인하고, 웹이면 구글 지도 스크립트를 불러온다.
// 안드로이드: android/local.properties 의 MAPS_API_KEY 로 바로 쓴다.
// 웹: 빌드할 때 --dart-define=MAPS_WEB_KEY=웹용키 를 넣으면 그 키로 구글 지도 스크립트를 불러온다.
// 쓸 수 없으면(키 없음·iOS·불러오기 실패) false → 화면은 기존 무료 지도(OpenStreetMap)를 쓴다.
export 'google_maps_loader_stub.dart'
    if (dart.library.js_interop) 'google_maps_loader_web.dart';
