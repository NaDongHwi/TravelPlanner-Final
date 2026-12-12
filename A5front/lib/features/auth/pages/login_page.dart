import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/network/planner_api.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  Map<String, dynamic>? _ticket;
  bool _preparing = false, _polling = false;
  int _attempt = 0;
  @override
  void dispose() {
    _attempt++;
    final ticket = _ticket;
    if (ticket != null)
      unawaited(
        PlannerApi.instance.cancelSocialLogin(ticket).catchError((_) {}),
      );
    super.dispose();
  }

  void _notice(Object e) {
    if (mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
  }

  Future<void> _socialLogin(String provider) async {
    if (_preparing || _ticket != null) return;
    setState(() => _preparing = true);
    try {
      final ticket = await PlannerApi.instance.beginSocialLogin(provider);
      if (!mounted) {
        await PlannerApi.instance.cancelSocialLogin(ticket);
        return;
      }
      setState(() => _ticket = ticket);
      if (!kIsWeb) await _openSocialBrowser();
    } catch (e) {
      _notice(e);
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  void _cancelSocial() {
    _attempt++;
    final ticket = _ticket;
    setState(() {
      _ticket = null;
      _polling = false;
    });
    if (ticket != null)
      unawaited(
        PlannerApi.instance.cancelSocialLogin(ticket).catchError((_) {}),
      );
  }

  Future<void> _openSocialBrowser() async {
    final ticket = _ticket;
    if (ticket == null || _polling) return;
    // A separate web button keeps the browser launch within a direct user gesture.
    bool launched;
    try {
      launched = await launchUrl(
        Uri.parse(ticket['startUrl'].toString()),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      _notice(e);
      return;
    }
    if (!mounted || !identical(_ticket, ticket)) return;
    if (!launched) {
      _notice('브라우저를 열 수 없습니다. 팝업 허용 후 다시 눌러주세요.');
      return;
    }
    final attempt = ++_attempt, revision = PlannerApi.instance.sessionRevision;
    setState(() => _polling = true);
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    try {
      while (mounted &&
          attempt == _attempt &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!mounted || attempt != _attempt) return;
        try {
          if (await PlannerApi.instance.pollSocialLogin(
            ticket,
            revision: revision,
            isActive: () => mounted && attempt == _attempt,
          )) {
            if (mounted && attempt == _attempt) {
              _ticket = null;
              context.go(AppRoutes.home);
            }
            return;
          }
        } on PlannerApiException catch (e) {
          if (!e.retryable) rethrow;
        }
      }
      if (mounted && attempt == _attempt) _notice('로그인 시간이 만료되었습니다. 다시 시도하세요.');
    } catch (e) {
      _notice(e);
    } finally {
      if (mounted && attempt == _attempt) {
        setState(() {
          _ticket = null;
          _polling = false;
        });
        unawaited(
          PlannerApi.instance.cancelSocialLogin(ticket).catchError((_) {}),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1B2A4A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 직접 그린 일본 풍경(노을 하늘 · 해 · 설산 · 바다) 배경
          const CustomPaint(painter: _JapanScenePainter()),
          SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_preparing)
                          const LinearProgressIndicator(
                            color: Colors.white,
                            backgroundColor: Colors.white24,
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 40, 28, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .16),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: .3),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.location_on_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Travel Planner',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 22),
                              const Text(
                                '일본 여행,\n일정은 알아서.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                  letterSpacing: -0.8,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black26,
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '도시와 날짜만 고르면 동선·식사·교통까지\n하루 일정을 만들어 드려요.',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: .88),
                                  fontSize: 15,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(height: 32),
                        Container(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            26,
                            24,
                            20 + MediaQuery.paddingOf(context).bottom,
                          ),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(24),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_ticket != null) ...[
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoft,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        _polling
                                            ? '브라우저에서 로그인한 뒤 이 화면으로 돌아오세요.'
                                            : '브라우저를 열어 로그인을 계속하세요.',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: AppColors.primaryDark,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (!_polling) ...[
                                        const SizedBox(height: 10),
                                        FilledButton(
                                          onPressed: _openSocialBrowser,
                                          child: const Text('브라우저 로그인 열기'),
                                        ),
                                      ],
                                      TextButton(
                                        onPressed: _cancelSocial,
                                        child: const Text('로그인 취소'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              const Text(
                                '간편하게 시작하기',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _LoginButton(
                                text: '카카오로 계속하기',
                                iconText: '',
                                icon: Icons.chat_bubble_rounded,
                                backgroundColor: const Color(0xFFFEE500),
                                textColor: const Color(0xFF191919),
                                onTap: () => _socialLogin('kakao'),
                              ),
                              const SizedBox(height: 10),
                              _LoginButton(
                                text: '네이버로 계속하기',
                                iconText: 'N',
                                backgroundColor: const Color(0xFF03C75A),
                                textColor: Colors.white,
                                onTap: () => _socialLogin('naver'),
                              ),
                              const SizedBox(height: 10),
                              _LoginButton(
                                text: 'Google로 계속하기',
                                iconText: 'G',
                                backgroundColor: Colors.white,
                                textColor: AppColors.textPrimary,
                                borderColor: AppColors.border,
                                onTap: () => _socialLogin('google'),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: () =>
                                    context.go(AppRoutes.emailLogin),
                                child: const Text('이메일로 로그인 / 회원가입'),
                              ),
                              const Text(
                                '로그인 시 이용약관 및 개인정보처리방침에 동의하게 됩니다.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 로그인 화면 배경: 노을 하늘, 해, 눈 덮인 산, 바다를 단순한 도형으로 그린다 (외부 이미지 없음)
class _JapanScenePainter extends CustomPainter {
  const _JapanScenePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    // 하늘
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B2A4A), Color(0xFF3D5A98), Color(0xFFF08A7E), Color(0xFFFFC98B)],
          stops: [0, .28, .5, .64],
        ).createShader(rect),
    );

    // 해
    final sun = Offset(w * .72, h * .4);
    canvas.drawCircle(
      sun,
      w * .2,
      Paint()..color = const Color(0x33FFF3D6),
    );
    canvas.drawCircle(
      sun,
      w * .13,
      Paint()..color = const Color(0xFFFFE7B8),
    );

    // 뒤쪽 산 줄기
    final far = Path()
      ..moveTo(0, h * .54)
      ..quadraticBezierTo(w * .2, h * .47, w * .38, h * .52)
      ..quadraticBezierTo(w * .7, h * .45, w, h * .5)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(far, Paint()..color = const Color(0xFF7A6E9E));

    // 큰 설산
    final peak = Offset(w * .36, h * .34);
    final mountain = Path()
      ..moveTo(-w * .1, h * .62)
      ..lineTo(peak.dx - w * .07, peak.dy + h * .012)
      ..quadraticBezierTo(peak.dx, peak.dy - h * .006, peak.dx + w * .07, peak.dy + h * .012)
      ..lineTo(w * .86, h * .62)
      ..close();
    canvas.drawPath(mountain, Paint()..color = const Color(0xFF3E4A7A));

    // 눈 덮인 꼭대기
    final snow = Path()
      ..moveTo(peak.dx - w * .07, peak.dy + h * .012)
      ..quadraticBezierTo(peak.dx, peak.dy - h * .006, peak.dx + w * .07, peak.dy + h * .012)
      ..lineTo(peak.dx + w * .13, peak.dy + h * .06)
      ..lineTo(peak.dx + w * .08, peak.dy + h * .05)
      ..lineTo(peak.dx + w * .04, peak.dy + h * .068)
      ..lineTo(peak.dx, peak.dy + h * .05)
      ..lineTo(peak.dx - w * .05, peak.dy + h * .07)
      ..lineTo(peak.dx - w * .09, peak.dy + h * .052)
      ..lineTo(peak.dx - w * .13, peak.dy + h * .062)
      ..close();
    canvas.drawPath(snow, Paint()..color = const Color(0xFFF4F1FA));

    // 바다
    final sea = Rect.fromLTWH(0, h * .6, w, h * .4);
    canvas.drawRect(
      sea,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2E3F72), Color(0xFF1B2A4A)],
        ).createShader(sea),
    );
    final wave = Paint()
      ..color = const Color(0x40FFFFFF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final y = h * (.63 + i * .028);
      final x = w * (.08 + (i % 2) * .3);
      canvas.drawLine(Offset(x, y), Offset(x + w * .22, y), wave);
      canvas.drawLine(Offset(x + w * .42, y + 6), Offset(x + w * .58, y + 6), wave);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LoginButton extends StatelessWidget {
  final String text;
  final String iconText;
  final IconData? icon;
  final Color backgroundColor;
  final Color textColor;
  final Color? borderColor;
  final VoidCallback onTap;

  const _LoginButton({
    required this.text,
    required this.iconText,
    this.icon,
    required this.backgroundColor,
    required this.textColor,
    required this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: borderColor == null
                ? null
                : Border.all(color: borderColor!, width: 1),
          ),
          child: Row(
            children: [
              if (icon != null)
                Icon(icon, color: textColor, size: 20)
              else
                Text(
                iconText,
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 36),
            ],
          ),
        ),
      ),
    );
  }
}
