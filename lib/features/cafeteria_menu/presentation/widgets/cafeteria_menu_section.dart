import 'dart:async';

import 'package:flutter/services.dart';
import 'package:hongik_ingan/core/haptics/app_haptics.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_dialog.dart';
import 'package:hongik_ingan/core/presentation/widgets/app_snack_bar.dart';
import 'package:hongik_ingan/core/presentation/widgets/keep_words_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongik_ingan/core/theme/color.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/cafeteria_menu/domain/cafeteria_menu.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/cafeteria_menu_display_formatter.dart';
import 'package:hongik_ingan/features/cafeteria_menu/presentation/widgets/meal_choice_controls.dart';

class CafeteriaMenuSection extends StatelessWidget {
  const CafeteriaMenuSection({
    super.key,
    required this.cafeteria,
    this.voteDate,
  });

  final CafeteriaMenu cafeteria;
  final DateTime? voteDate;

  @override
  Widget build(BuildContext context) {
    final palette =
        Theme.of(context).extension<HongikPalette>() ?? HongikPalette.light;
    final groups = [
      for (final type in MealType.values)
        cafeteria.meals
            .where((meal) => meal.type == type && meal.items.isNotEmpty)
            .toList(growable: false),
    ].where((meals) => meals.isNotEmpty).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeepWordsText(
          [
            if (cafeteria.priceInfo.trim().isNotEmpty)
              cafeteria.priceInfo.trim(),
            '식단을 길게 누르면 복사돼요.',
          ].join(' · '),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: palette.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 6),
        for (final meals in groups) ...[
          Divider(height: 1, color: palette.cardOutline),
          const SizedBox(height: 6),
          _MealSection(
            cafeteriaName: cafeteria.name,
            date: voteDate,
            meals: meals,
            voteDate: cafeteria.isDormitory ? voteDate : null,
          ),
          if (meals != groups.last) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _MealSection extends StatelessWidget {
  const _MealSection({
    required this.cafeteriaName,
    required this.meals,
    this.date,
    this.voteDate,
  });

  final String cafeteriaName;
  final DateTime? date;
  final List<MealMenu> meals;
  final DateTime? voteDate;

  String? _optionLabelFor(int index) {
    if (meals.length <= 1) return null;
    if (meals.length == 2) return index == 0 ? 'A안' : 'B안';
    return '식단 ${index + 1}';
  }

  Future<void> _copyMeal(
    BuildContext context, {
    required MealMenu meal,
    String? optionLabel,
  }) async {
    final text = CafeteriaMenuDisplayFormatter.mealCopyText(
      cafeteriaName: cafeteriaName,
      meal: meal,
      date: date,
      optionLabel: optionLabel,
    );
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      copied = true;
    } on Object {
      copied = false;
    }
    if (copied) AppHaptics.instance.complete();
    if (!context.mounted) return;
    final label = CafeteriaMenuDisplayFormatter.mealLabel(
      meal,
      optionLabel: optionLabel,
    );
    showAppSnackBar(
      context,
      copied ? '$label 메뉴를 복사했어요.' : '메뉴를 복사하지 못했어요.',
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.extension<HongikPalette>() ?? HongikPalette.light;
    final hasChoices = meals.length > 1;
    final sameTime = meals.every((meal) => meal.time == meals.first.time);
    final sharedTime = sameTime ? meals.first.time.trim() : '';
    final title = meals.first.type.label;
    final chooseOne = hasChoices && meals.first.type == MealType.lunch;
    final hasVote =
        voteDate != null &&
        meals.first.type == MealType.lunch &&
        meals.length == 2;
    final icon = switch (meals.first.type) {
      MealType.breakfast => Icons.wb_twilight_rounded,
      MealType.lunch => Icons.wb_sunny_rounded,
      MealType.dinner => Icons.nightlight_round,
    };

    Widget mealContent(MealMenu meal) {
      final optionLabel = hasChoices && !hasVote
          ? _optionLabelFor(meals.indexOf(meal))
          : null;
      return Semantics(
        container: hasChoices,
        label: hasChoices && !hasVote && meal.option == null
            ? optionLabel
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (optionLabel != null) ...[
              Text(
                optionLabel,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
            ],
            if (!sameTime) ...[
              Text(
                meal.time.trim().isEmpty ? '운영 시간 미제공' : meal.time.trim(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
            ],
            _MealItems(items: meal.items),
          ],
        ),
      );
    }

    final headerHeight = MediaQuery.textScalerOf(context).scale(15) * 26 / 15;

    Widget header(bool closed, Widget? warningIcon) {
      final heading = Semantics(
        header: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                height: headerHeight,
                child: Icon(icon, size: 18, color: theme.colorScheme.onSurface),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text.rich(
                TextSpan(
                  text: title,
                  children: [
                    if (hasVote && closed)
                      TextSpan(
                        text: ' · 투표 마감',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                          fontWeight: FontWeight.normal,
                        ),
                      )
                    else if (chooseOne && !sharedTime.contains('택1'))
                      const TextSpan(text: ' · 택1'),
                  ],
                ),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 15,
                  height: 26 / 15,
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (warningIcon != null) ...[const SizedBox(width: 2), warningIcon],
          ],
        ),
      );
      final time = Text(
        sharedTime.isEmpty ? '운영 시간 미제공' : sharedTime,
        style: theme.textTheme.bodySmall?.copyWith(
          color: palette.textSecondary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      if (!hasVote) {
        return Wrap(
          key: const ValueKey('meal-section-header'),
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [heading, if (sameTime) time],
        );
      }
      return Row(
        key: const ValueKey('meal-section-header'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: heading),
          SizedBox(
            height: headerHeight,
            child: Center(
              child: IconButton(
                onPressed: () => _showVoteInfo(context),
                tooltip: '학식 투표 안내',
                constraints: BoxConstraints(
                  minWidth: 36,
                  minHeight: headerHeight,
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  minimumSize: Size(36, headerHeight),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                ),
                icon: Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: palette.textSecondary,
                  semanticLabel: '학식 투표 안내',
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 6,
                runSpacing: 4,
                children: [if (sameTime) time],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasVote) ...[header(false, null), const SizedBox(height: 4)],
        if (hasVote)
          MealChoiceControls(
            date: voteDate!,
            meals: meals,
            itemBuilder: mealContent,
            headerBuilder: header,
            onLongPressMeal: (meal, index) {
              unawaited(
                _copyMeal(
                  context,
                  meal: meal,
                  optionLabel: _optionLabelFor(index),
                ),
              );
            },
          )
        else
          MealOptionsLayout(
            children: [
              for (var i = 0; i < meals.length; i++)
                Semantics(
                  onLongPress: () {
                    unawaited(
                      _copyMeal(
                        context,
                        meal: meals[i],
                        optionLabel: _optionLabelFor(i),
                      ),
                    );
                  },
                  onLongPressHint: '메뉴 복사',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('meal-copy-${meals[i].type.name}-$i'),
                      excludeFromSemantics: true,
                      onLongPress: () {
                        unawaited(
                          _copyMeal(
                            context,
                            meal: meals[i],
                            optionLabel: _optionLabelFor(i),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: mealContent(meals[i]),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _showVoteInfo(BuildContext context) {
    return showAppDialog<void>(
      context: context,
      builder: (context) => AppDialog(
        title: const Text('학식 투표 안내'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppDialogInfoRow(
              title: '투표 방법',
              description:
                  '로그인 없이 투표할 수 있어요. 메뉴를 다시 누르면 취소되고, 식단 날짜의 밤 12시에 마감돼요.',
            ),
            SizedBox(height: 14),
            AppDialogInfoRow(
              title: '투표 기록',
              description: '학번과 비밀번호는 보내지 않아요. 기기나 브라우저를 바꾸거나 저장 정보를 지우면 이전 선택을 불러올 수 없고, 다시 투표하면 따로 집계돼요.',
            ),
          ],
        ),
        action: FilledButton(
          style: tonalButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('닫기'),
        ),
      ),
    );
  }
}

class _MealItems extends StatelessWidget {
  const _MealItems({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontSize: 15, height: 22 / 15);
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns =
            items.length > 1 &&
            constraints.maxWidth >= 240 * textScaler.scale(14) / 14;
        const spacing = 12.0;
        final columnWidth = (constraints.maxWidth - spacing) / 2;

        double itemWidth(String item) {
          if (!twoColumns) return constraints.maxWidth;
          final painter = TextPainter(
            text: TextSpan(text: item, style: style),
            textDirection: Directionality.of(context),
            textScaler: textScaler,
            locale: Localizations.maybeLocaleOf(context),
            maxLines: 2,
          )..layout(maxWidth: columnWidth);
          final needsFullWidth = painter.didExceedMaxLines;
          painter.dispose();
          return needsFullWidth ? constraints.maxWidth : columnWidth;
        }

        return Wrap(
          spacing: spacing,
          children: [
            for (final item in items)
              SizedBox(
                width: itemWidth(item),
                child: Text(item, style: style),
              ),
          ],
        );
      },
    );
  }
}
