/// 테마는 서버와 주고받을 때 원래 이름(예: "맛집")을 쓰고, 화면에는 바뀐 이름(예: "식도락")으로 보여 준다.
const themeDisplayNames = {'맛집': '식도락'};

/// 화면에 보여 줄 테마 이름
String themeLabel(String theme) => themeDisplayNames[theme] ?? theme;
