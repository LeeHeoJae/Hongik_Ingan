import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'keep_words_text.dart';
import 'press_scale.dart';

class CodeEntryField extends StatelessWidget {
  const CodeEntryField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.length,
    required this.label,
    required this.onChanged,
    required this.onSubmitted,
    this.focusNode,
    this.readOnly = false,
    this.error,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final int length;
  final String label;
  final bool readOnly;
  final String? error;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  static const verticalPadding = 14.0;

  /// Large digits that stop growing where six of them still fit a phone.
  static TextStyle textStyle(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(30) / 30;
    return TextStyle(
      fontSize: math.min(30, 48 / scale),
      height: 1.2,
      letterSpacing: 8,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: fieldKey,
    controller: controller,
    focusNode: focusNode,
    autofocus: true,
    readOnly: readOnly,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.oneTimeCode],
    autocorrect: false,
    enableSuggestions: false,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    maxLength: length,
    textAlign: TextAlign.center,
    scrollPadding: const EdgeInsets.all(12),
    style: textStyle(context),
    decoration: InputDecoration(
      labelText: label,
      error: error == null ? null : KeepWordsText(error!),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      counterText: '',
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: verticalPadding,
      ),
    ),
    onChanged: onChanged,
    onSubmitted: onSubmitted,
  );
}

class CodeEntryHeading extends StatelessWidget {
  const CodeEntryHeading({super.key, required this.title, this.onClose});

  static const titleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.bold,
    height: 1.4,
  );

  final String title;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Semantics(
            header: true,
            label: title,
            excludeSemantics: true,
            child: Text(title, style: titleStyle),
          ),
        ),
      ),
      IconButton(
        onPressed: onClose,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: const Icon(Icons.close_rounded, semanticLabel: '닫기'),
      ),
    ],
  );
}

class CodeEntryAction extends StatelessWidget {
  const CodeEntryAction({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => PressScale(
    child: ElevatedButton(
      onPressed: onPressed,
      style: const ButtonStyle(enableFeedback: false),
      child: Text(label),
    ),
  );
}
