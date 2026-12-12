import 'package:flutter/material.dart';

/// 안쪽 입력칸을 누르면(자판이 올라오면) 그 칸이 자판·아래 버튼에 가리지 않도록
/// 화면 위쪽으로 끌어올린다. 자판이 다 올라온 뒤에 한 번 더 맞춘다.
class RevealOnFocus extends StatelessWidget {
  const RevealOnFocus({super.key, required this.child, this.alignment = .3});

  final Widget child;

  /// 0이면 화면 맨 위, 1이면 맨 아래에 맞춘다
  final double alignment;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) {
      if (focused) revealAboveKeyboard(context, alignment: alignment);
    },
    child: child,
  );
}

/// [context] 위치의 위젯이 보이도록 스크롤한다 (자판이 올라오는 시간을 기다려 두 번)
void revealAboveKeyboard(BuildContext context, {double alignment = .3}) {
  for (final ms in const [120, 450]) {
    Future<void>.delayed(Duration(milliseconds: ms), () {
      if (!context.mounted) return;
      final box = context.findRenderObject();
      if (box == null || !box.attached) return;
      Scrollable.ensureVisible(
        context,
        alignment: alignment,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }
}
