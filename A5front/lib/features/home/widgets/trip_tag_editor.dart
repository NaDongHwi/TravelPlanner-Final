import 'package:flutter/material.dart';

import '../../../core/network/planner_api.dart';
import '../../../core/theme/app_colors.dart';
import 'trip_summary.dart';

/// 여행 태그 편집 시트. 앱 테마에서 고르거나 직접 입력한다. 저장하면 서버가 정리한 태그를 돌려준다.
Future<List<String>?> showTripTagEditor(
  BuildContext context,
  TripSummary trip, {
  PlannerApi? api,
}) => showModalBottomSheet<List<String>>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _TripTagEditor(trip: trip, api: api ?? PlannerApi.instance),
);

class _TripTagEditor extends StatefulWidget {
  const _TripTagEditor({required this.trip, required this.api});
  final TripSummary trip;
  final PlannerApi api;
  @override
  State<_TripTagEditor> createState() => _TripTagEditorState();
}

class _TripTagEditorState extends State<_TripTagEditor> {
  static const maxTags = 10, maxLength = 12;
  late final List<String> _tags = [...widget.trip.tags];
  final _input = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _toggle(String tag) => setState(() {
    _error = null;
    if (!_tags.remove(tag)) {
      if (_tags.length >= maxTags) {
        _error = '태그는 $maxTags개까지 달 수 있어요.';
      } else {
        _tags.add(tag);
      }
    }
  });

  void _addTyped() {
    var text = _input.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.startsWith('#')) text = text.substring(1).trim();
    if (text.isEmpty) return;
    if (text.length > maxLength) text = text.substring(0, maxLength).trim();
    setState(() {
      _error = null;
      if (_tags.contains(text)) {
        _input.clear();
        return;
      }
      if (_tags.length >= maxTags) {
        _error = '태그는 $maxTags개까지 달 수 있어요.';
        return;
      }
      _tags.add(text);
      _input.clear();
    });
  }

  Future<void> _save() async {
    if (_input.text.trim().isNotEmpty) _addTyped();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.api.updatePlanTags(widget.trip.id, _tags);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = '저장하지 못했어요. $e';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final custom = _tags
        .where((t) => !TripSummary.appThemes.contains(t))
        .toList();
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '태그 편집',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.trip.title,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 22),
                  const _Label('테마에서 고르기'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final theme in TripSummary.appThemes)
                        FilterChip(
                          key: ValueKey('tag-theme-$theme'),
                          label: Text(theme),
                          selected: _tags.contains(theme),
                          onSelected: (_) => _toggle(theme),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const _Label('직접 입력'),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('tag-input'),
                          controller: _input,
                          maxLength: maxLength,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _addTyped(),
                          decoration: InputDecoration(
                            hintText: '예: 가족여행, 졸업여행',
                            prefixText: '# ',
                            counterText: '',
                            filled: true,
                            fillColor: AppColors.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: _addTyped,
                          child: const Text('추가'),
                        ),
                      ),
                    ],
                  ),
                  if (custom.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in custom)
                          InputChip(
                            label: Text('#$tag'),
                            onDeleted: () => _toggle(tag),
                            deleteIcon: const Icon(Icons.close, size: 16),
                          ),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const ValueKey('tag-save'),
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? '저장 중…' : '저장 (${_tags.length})'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
      ),
    ),
  );
}
