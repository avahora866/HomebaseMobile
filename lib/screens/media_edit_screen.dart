import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/media.dart';
import '../providers/media_provider.dart';
import '../theme/app_theme.dart';
import '../utils/media_logic.dart';
import '../widgets/media_rating_stars.dart';

/// The edit form for [item]. Pops with the updated item after a save, or
/// null when nothing changed / cancelled.
class MediaEditScreen extends StatefulWidget {
  final MediaItem item;
  final MediaTypeInfo info;
  const MediaEditScreen({super.key, required this.item, required this.info});

  @override
  State<MediaEditScreen> createState() => _MediaEditScreenState();
}

class _MediaEditScreenState extends State<MediaEditScreen> {
  final Map<String, dynamic> _edited = {};
  final Map<String, TextEditingController> _ctrls = {};
  // Pending (typed, unconfirmed) text of each labels field.
  final Map<String, TextEditingController> _labelCtrls = {};
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final f in widget.info.fields) {
      final v = widget.item[f.key];
      switch (f.input) {
        case 'labels':
          _edited[f.key] = List<String>.of(widget.item.labels(f.key));
          _labelCtrls[f.key] = TextEditingController();
        case 'boolean' || 'rating' || 'date':
          _edited[f.key] = v;
        case 'text' || 'url' || 'longtext' || 'number':
          _edited[f.key] = v;
          _ctrls[f.key] = TextEditingController(text: v == null ? '' : '$v');
        default:
          _edited[f.key] = v;
      }
    }
  }

  @override
  void dispose() {
    for (final c in [..._ctrls.values, ..._labelCtrls.values]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String>? _options(MediaFieldInfo f) {
    final info = widget.info;
    final by = switch (f.input) {
      'status' || 'publicationStatus' || 'kind' => f.input,
      _ => null,
    };
    return switch (by) {
      'status' => info.statuses,
      'publicationStatus' => info.publicationStatuses,
      'kind' => info.kinds,
      _ => null,
    };
  }

  Future<void> _save() async {
    if (_saving) return;
    // Like the web form: text typed into a labels field counts as added.
    for (final e in _labelCtrls.entries) {
      final v = e.value.text.trim();
      if (v.isEmpty) continue;
      final list = _edited[e.key] as List<String>;
      if (!list.any((x) => x.toLowerCase() == v.toLowerCase())) {
        _edited[e.key] = [...list, v];
      }
      e.value.clear();
    }
    final patch = buildPatch(widget.item, _edited, widget.info.fields);
    if (patch.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final (updated, error) = await context.read<MediaProvider>().save(
      widget.item,
      patch,
    );
    if (!mounted) return;
    if (updated != null) {
      Navigator.of(context).pop(updated);
    } else {
      setState(() {
        _saving = false;
        _error =
            error ?? 'Another change is still saving. Try again in a moment.';
      });
    }
  }

  InputDecoration get _decoration => InputDecoration(
    filled: true,
    fillColor: AppColors.surface,
    isDense: true,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final suggestions =
        context.read<MediaProvider>().itemsByType[widget.item.mediaType] ??
        const <MediaItem>[];
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          title: Text('Edit ${widget.info.label}'),
          actions: [
            TextButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
        body: Column(
          children: [
            if (_error != null)
              Container(
                width: double.infinity,
                color: AppColors.surface,
                padding: const EdgeInsets.all(14),
                child: Text(
                  _error!,
                  style: AppTypography.body(13, weight: FontWeight.w600),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  for (final f in widget.info.fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.label,
                            style: AppTypography.body(
                              12,
                              weight: FontWeight.w600,
                              color: AppColors.ink(0.6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _input(f, labelOptions(suggestions, f.key)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _input(MediaFieldInfo f, List<String> suggestions) {
    final options = _options(f);
    if (options != null) {
      final current = _edited[f.key] as String?;
      final all = [
        ...options,
        if (current != null && !options.contains(current)) current,
      ];
      return DropdownButtonFormField<String?>(
        key: Key('field-${f.key}'),
        initialValue: current,
        isExpanded: true,
        decoration: _decoration,
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('None')),
          for (final o in all)
            DropdownMenuItem<String?>(value: o, child: Text(o)),
        ],
        onChanged: _saving ? null : (v) => setState(() => _edited[f.key] = v),
      );
    }
    switch (f.input) {
      case 'number':
        return TextField(
          key: Key('field-${f.key}'),
          controller: _ctrls[f.key],
          enabled: !_saving,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: _decoration,
          onChanged: (v) => _edited[f.key] = v,
        );
      case 'boolean':
        return Align(
          alignment: Alignment.centerLeft,
          child: Switch(
            key: Key('field-${f.key}'),
            value: _edited[f.key] == true,
            onChanged: _saving
                ? null
                : (v) => setState(() => _edited[f.key] = v),
          ),
        );
      case 'rating':
        return MediaRatingStars(
          value: (_edited[f.key] as num?)?.toDouble(),
          wholeStarsOnly: widget.info.wholeStarsOnly,
          enabled: !_saving,
          onChanged: (r) => setState(() => _edited[f.key] = r),
        );
      case 'date':
        return _dateInput(f);
      case 'labels':
        return _LabelsInput(
          key: Key('field-${f.key}'),
          controller: _labelCtrls[f.key]!,
          values: _edited[f.key] as List<String>,
          suggestions: suggestions,
          enabled: !_saving,
          decoration: _decoration,
          onChanged: (v) => setState(() => _edited[f.key] = v),
        );
      default:
        return TextField(
          key: Key('field-${f.key}'),
          controller: _ctrls[f.key],
          enabled: !_saving,
          keyboardType: f.input == 'url'
              ? TextInputType.url
              : TextInputType.text,
          minLines: f.input == 'longtext' ? 4 : 1,
          maxLines: f.input == 'longtext' ? 10 : 1,
          decoration: _decoration,
          onChanged: (v) => _edited[f.key] = v,
        );
    }
  }

  Widget _dateInput(MediaFieldInfo f) {
    final value = _edited[f.key] as String?;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            key: Key('field-${f.key}'),
            onPressed: _saving
                ? null
                : () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(value ?? '') ?? DateTime.now(),
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      final m = picked.month.toString().padLeft(2, '0');
                      final d = picked.day.toString().padLeft(2, '0');
                      setState(() => _edited[f.key] = '${picked.year}-$m-$d');
                    }
                  },
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(value ?? 'None'),
            ),
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: 'Clear ${f.label}',
            icon: const Icon(Icons.close),
            onPressed: _saving
                ? null
                : () => setState(() => _edited[f.key] = null),
          ),
      ],
    );
  }
}

class _LabelsInput extends StatefulWidget {
  final TextEditingController controller;
  final List<String> values;
  final List<String> suggestions;
  final bool enabled;
  final InputDecoration decoration;
  final ValueChanged<List<String>> onChanged;
  const _LabelsInput({
    super.key,
    required this.controller,
    required this.values,
    required this.suggestions,
    required this.enabled,
    required this.decoration,
    required this.onChanged,
  });

  @override
  State<_LabelsInput> createState() => _LabelsInputState();
}

class _LabelsInputState extends State<_LabelsInput> {
  TextEditingController get _ctrl => widget.controller;

  void _add(String raw) {
    final v = raw.trim();
    _ctrl.clear();
    if (v.isEmpty || widget.values.any((x) => x.toLowerCase() == v.toLowerCase())) return;
    widget.onChanged([...widget.values, v]);
  }

  @override
  Widget build(BuildContext context) {
    final typed = _ctrl.text.trim().toLowerCase();
    final unused = [
      for (final s in widget.suggestions)
        if (!widget.values.any((x) => x.toLowerCase() == s.toLowerCase()) &&
            (typed.isEmpty || s.toLowerCase().contains(typed)))
          s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.values.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in widget.values)
                InputChip(
                  label: Text(v),
                  onDeleted: widget.enabled
                      ? () => widget.onChanged([...widget.values]..remove(v))
                      : null,
                ),
            ],
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _ctrl,
          enabled: widget.enabled,
          textInputAction: TextInputAction.done,
          decoration: widget.decoration.copyWith(hintText: 'Add…'),
          onChanged: (_) => setState(() {}),
          onSubmitted: _add,
        ),
        if (unused.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in unused.take(12))
                ActionChip(
                  label: Text(s),
                  onPressed: widget.enabled ? () => _add(s) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
