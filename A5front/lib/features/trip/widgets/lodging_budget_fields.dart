import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/state/trip_draft.dart';
import '../../../core/state/money_display.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/network/planner_api.dart';
import '../../../core/theme/app_colors.dart';

class LodgingBudgetFields extends StatefulWidget {
  const LodgingBudgetFields({super.key, this.api});
  final PlannerApi? api;
  @override
  State<LodgingBudgetFields> createState() => _LodgingBudgetFieldsState();
}

class _LodgingBudgetFieldsState extends State<LodgingBudgetFields> {
  final d = TripDraft.instance;
  late final controller = TextEditingController(
    text: _grouped(
      d.hotelBudgetInput ??
          (d.hotelBudgetCurrency == 'JPY' ? d.hotelBudgetYen : null),
    ),
  );

  /// 1500000 → "1,500,000" (빈 값은 빈 글자)
  static String _grouped(num? value) =>
      value == null ? '' : NumberFormat('#,##0').format(value);

  /// 1500000 → "150만", 152300 → "15만 2,300" : 0 개수를 한눈에 확인하게
  static String _korean(int value) {
    final eok = value ~/ 100000000, man = (value % 100000000) ~/ 10000;
    final rest = value % 10000;
    return [
      if (eok > 0) '$eok억',
      if (man > 0) '${NumberFormat('#,##0').format(man)}만',
      if (rest > 0 || value == 0) NumberFormat('#,##0').format(rest),
    ].join(' ');
  }
  Map<String, dynamic>? rate;
  bool loading = true;
  bool failed = false;
  String get currency => d.hotelBudgetCurrency;
  num? get krwPerJpy => rate?['krwPerJpy'] as num?;
  String money(num amount) => NumberFormat('#,##0').format(amount);
  @override
  void initState() {
    super.initState();
    d.hotelBudgetConversionPending =
        currency == 'KRW' && d.hotelBudgetInput != null;
    loadRate();
  }

  Future<void> loadRate() async {
    try {
      final preferred = await (widget.api ?? PlannerApi.instance)
          .getHotelCurrencyPreference();
      if (!mounted) return;
      (widget.api ?? PlannerApi.instance).money.configure(currency: preferred);
      if (!d.hotelBudgetCurrencyChosen && d.hotelBudgetInput == null) {
        setState(() {
          if (d.hotelBudgetCurrency != preferred) {
            controller.text = preferred == 'JPY'
                ? _grouped(d.hotelBudgetYen)
                : '';
          }
          d.hotelBudgetCurrency = preferred;
        });
      }
    } catch (_) {}
    if (!mounted) return;
    try {
      final value = await (widget.api ?? PlannerApi.instance).getExchangeRate();
      if (mounted)
        setState(() {
          rate = value;
          (widget.api ?? PlannerApi.instance).money.configure(
            rate: value['krwPerJpy'] as num?,
          );
          failed = false;
          if (currency == 'KRW' &&
              d.hotelBudgetInput == null &&
              d.hotelBudgetYen != null &&
              controller.text.isEmpty) {
            controller.text = _grouped(
              MoneyDisplay.roundWon(
                d.hotelBudgetYen! * (value['krwPerJpy'] as num),
              ),
            );
          }
          sync();
        });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void sync() {
    final input = int.tryParse(controller.text.replaceAll(',', ''));
    d.hotelBudgetInput = input;
    d.hotelBudgetConversionPending =
        currency == 'KRW' && input != null && krwPerJpy == null;
    d.hotelBudgetYen = input == null
        ? null
        : currency == 'JPY'
        ? input
        : krwPerJpy == null
        ? null
        : (input / krwPerJpy!).floor();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('숙소 요금 상한 · 선택', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            '숙소 요금만 해당하며, 식비·교통비·관광 비용은 포함하지 않습니다.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'perNight', label: Text('하루 숙박비')),
              ButtonSegment(value: 'total', label: Text('전체 숙박비')),
            ],
            selected: {d.hotelBudgetMode},
            onSelectionChanged: (v) =>
                setState(() => d.hotelBudgetMode = v.first),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'KRW',
                label: const Text('원 (KRW)'),
                enabled: krwPerJpy != null,
              ),
              const ButtonSegment(value: 'JPY', label: Text('엔 (JPY)')),
            ],
            selected: {currency},
            onSelectionChanged: (v) async {
              if (v.first == 'KRW' && currency != 'KRW') {
                final accepted = await showAppConfirmDialog(
                  context: context,
                  title: '원화 입력으로 변경할까요?',
                  message: MoneyDisplay.roundingNotice,
                  confirmText: '변경',
                );
                if (!mounted || !accepted) return;
              }
              setState(() {
                final yen = d.hotelBudgetYen;
                d.hotelBudgetCurrencyChosen = true;
                d.hotelBudgetCurrency = v.first;
                controller.text = yen == null
                    ? ''
                    : currency == 'JPY'
                    ? _grouped(yen)
                    : _grouped(MoneyDisplay.roundWon(yen * krwPerJpy!));
                sync();
              });
            },
          ),
          const SizedBox(height: 12),
          // 입력칸임이 바로 보이도록: 제목은 칸 위에, 칸은 테두리 있는 흰 상자
          Text(
            d.hotelBudgetMode == 'perNight' ? '1박 숙소 요금' : '전체 숙박비',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: const ValueKey('hotel-budget-input'),
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
              const _ThousandsFormatter(),
            ],
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: currency == 'JPY' ? '예: 15,000' : '예: 150,000',
              hintStyle: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: AppColors.textTertiary,
              ),
              suffixText: currency == 'JPY' ? '엔' : '원',
              suffixStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFB9C2D3), width: 1.4),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 2),
              ),
              helperText: '비워 두면 숙소 요금 제한 없이 일정을 만듭니다.',
              helperMaxLines: 2,
            ),
            onChanged: (_) => setState(sync),
          ),
          // 입력한 금액을 크게 다시 보여 줘서 0 개수 실수를 바로 알아보게 한다
          if (d.hotelBudgetInput != null) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('hotel-budget-confirm'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: d.hotelBudgetMode == 'perNight' ? '1박 ' : '전체 ',
                    ),
                    TextSpan(
                      text:
                          '${_korean(d.hotelBudgetInput!)} ${currency == 'JPY' ? '엔' : '원'}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (currency == 'KRW' && d.hotelBudgetYen != null)
                      TextSpan(
                        text: '  · 약 ${_grouped(d.hotelBudgetYen)}엔',
                      ),
                    if (currency == 'JPY' && krwPerJpy != null)
                      TextSpan(
                        text:
                            '  · 약 ${_grouped(MoneyDisplay.roundWon(d.hotelBudgetInput! * krwPerJpy!))}원',
                      ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
          if (rate != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '1엔 = ${krwPerJpy!.toStringAsFixed(2)}원',
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
            ),
          if (failed)
            TextButton(onPressed: loadRate, child: const Text('환율 다시 불러오기')),
          const SizedBox(height: 8),
          const Text(MoneyDisplay.roundingNotice),
          const SizedBox(height: 8),
          const Text(
            '등록된 평균 숙박요금으로 비교합니다. 실제 예약 요금과 환전 수수료에 따라 금액이 달라질 수 있습니다.',
          ),
        ],
      ),
    ),
  );
}

/// 숫자를 칠 때마다 1,500,000 처럼 세 자리마다 쉼표를 넣는다 (커서는 맨 뒤)
class _ThousandsFormatter extends TextInputFormatter {
  const _ThousandsFormatter();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = NumberFormat('#,##0').format(int.parse(digits));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
