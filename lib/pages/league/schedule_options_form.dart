import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../controllers/schedule_options_controller.dart';
import '../../design/tokens.dart';
import '../../domain/schedule/schedule_window.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/schedule_options.dart';

/// Fields of the schedule options dialog (S84): start and end date, playing weekdays, first match
/// time, slot length, the live preview and the inline window errors. Reads [controller] and calls
/// its setters only; no I/O.
class ScheduleOptionsForm extends StatelessWidget {
  const ScheduleOptionsForm({super.key, required this.controller});

  final ScheduleOptionsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final locale = Localizations.localeOf(context).toLanguageTag();
        final options = controller.options;
        final plan = controller.plan;
        final messages = <String>[
          if (controller.startInPast) l10n.scheduleWindowStartInPast,
          if (controller.windowError case final error?)
            _windowErrorText(l10n, error),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DateRow(
              label: l10n.scheduleStartDate,
              value: DateFormat.yMMMd(locale).format(options.startDay),
              onTap: () => _pickStart(context),
            ),
            const SizedBox(height: AppSpacing.sm),
            _EndDateRow(
              controller: controller,
              locale: locale,
              onPick: () => _pickEnd(context),
            ),
            const SizedBox(height: AppSpacing.md),
            _SectionTitle(l10n.scheduleWeekdays),
            const SizedBox(height: AppSpacing.sm),
            _WeekdayChips(controller: controller, locale: locale),
            const SizedBox(height: AppSpacing.md),
            _DateRow(
              label: l10n.scheduleFirstMatchTime,
              value: DateFormat.Hm(locale).format(
                DateTime(
                  2000,
                  1,
                  1,
                  options.firstMatchHour,
                  options.firstMatchMinute,
                ),
              ),
              onTap: () => _pickTime(context),
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<int>(
              initialValue: options.slotMinutes,
              decoration: InputDecoration(labelText: l10n.scheduleSlotMinutes),
              items: [
                for (final minutes in ScheduleOptions.allowedSlotMinutes)
                  DropdownMenuItem(
                    value: minutes,
                    child: Text(l10n.scheduleSlotOption(minutes)),
                  ),
              ],
              onChanged: (value) {
                if (value != null) controller.setSlotMinutes(value);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              liveRegion: true,
              child: Text(
                plan == null ? '' : _previewText(l10n, plan, locale),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            if (messages.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final message in messages)
                      Text(
                        message,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  /// First selectable day is today (local); the picker also stays within ten years.
  DateTime get _today => _dayOf(controller.now());

  DateTime get _lastDay => DateTime(_today.year + 10, _today.month, _today.day);

  DateTime _clampDay(DateTime day) => _clampTo(day, _today);

  DateTime _clampTo(DateTime day, DateTime first) {
    if (day.isBefore(first)) return first;
    if (day.isAfter(_lastDay)) return _lastDay;
    return day;
  }

  Future<void> _pickStart(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _clampDay(controller.options.startDay),
      firstDate: _today,
      lastDate: _lastDay,
    );
    if (picked != null) controller.setStartDay(_dayOf(picked));
  }

  /// The end date is picked from the later of today and the start day.
  Future<void> _pickEnd(BuildContext context) async {
    final options = controller.options;
    final first = _dayOf(options.startDay).isAfter(_today)
        ? _dayOf(options.startDay)
        : _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _clampTo(options.endDay ?? first, first),
      firstDate: first,
      lastDate: _lastDay,
    );
    if (picked != null) controller.setEndDay(_dayOf(picked));
  }

  Future<void> _pickTime(BuildContext context) async {
    final options = controller.options;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: options.firstMatchHour,
        minute: options.firstMatchMinute,
      ),
    );
    if (picked != null) controller.setFirstMatch(picked.hour, picked.minute);
  }
}

DateTime _dayOf(DateTime date) => DateTime(date.year, date.month, date.day);

/// Preview line (S84): match and playing day counts, the busiest day and the first and last match.
String _previewText(
  AppLocalizations l10n,
  ScheduleWindowPlan plan,
  String locale,
) {
  final format = DateFormat.yMMMd(locale).add_Hm();
  return l10n.scheduleWindowPreview(
    plan.matchCount,
    plan.dayCount,
    plan.maxPerDay,
    format.format(plan.firstDate),
    format.format(plan.lastDate),
  );
}

/// The message for one S83 window error. [ScheduleWindowTooManyMatches] shows the counts the
/// owner needs to change the window.
String _windowErrorText(AppLocalizations l10n, ScheduleWindowError error) {
  return switch (error) {
    ScheduleWindowNoWeekdays() => l10n.scheduleWindowNoWeekdays,
    ScheduleWindowEndBeforeStart() => l10n.scheduleWindowEndBeforeStart,
    ScheduleWindowNoCandidateDays() => l10n.scheduleWindowNoCandidateDays,
    ScheduleWindowSlotDoesNotFit() => l10n.scheduleWindowSlotDoesNotFit,
    ScheduleWindowTooManyMatches(
      :final maxPerDay,
      :final requiredPerDay,
      :final minimumDaysNeeded,
      :final candidateDays,
    ) =>
      l10n.scheduleWindowTooManyMatches(
        maxPerDay,
        requiredPerDay,
        minimumDaysNeeded,
        candidateDays,
      ),
  };
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.titleSmall);
}

/// A label and a value shown as one outlined button (48 dp tall). Opens a picker on tap.
class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            alignment: Alignment.centerLeft,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              Text(value, style: Theme.of(context).textTheme.bodyLarge),
            ],
          ),
        ),
      ),
    );
  }
}

/// The end date field, with a clear button when an end date is set.
class _EndDateRow extends StatelessWidget {
  const _EndDateRow({
    required this.controller,
    required this.locale,
    required this.onPick,
  });

  final ScheduleOptionsController controller;
  final String locale;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final end = controller.options.endDay;
    return Row(
      children: [
        Expanded(
          child: _DateRow(
            label: l10n.scheduleEndDate,
            value: end == null
                ? l10n.scheduleEndDateOpen
                : DateFormat.yMMMd(locale).format(end),
            onTap: onPick,
          ),
        ),
        if (end != null)
          IconButton(
            tooltip: l10n.scheduleEndDateClear,
            icon: const Icon(Icons.clear),
            onPressed: () => controller.setEndDay(null),
          ),
      ],
    );
  }
}

/// Seven weekday chips, Monday first. The last selected one cannot be deselected (the controller
/// ignores it).
class _WeekdayChips extends StatelessWidget {
  const _WeekdayChips({required this.controller, required this.locale});

  final ScheduleOptionsController controller;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final selected = controller.options.weekdays;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (
          var weekday = DateTime.monday;
          weekday <= DateTime.sunday;
          weekday++
        )
          FilterChip(
            label: Text(DateFormat.E(locale).format(_referenceDay(weekday))),
            tooltip: DateFormat.EEEE(locale).format(_referenceDay(weekday)),
            selected: selected.contains(weekday),
            onSelected: (value) =>
                controller.setWeekday(weekday, selected: value),
          ),
      ],
    );
  }

  /// 2024-01-01 is a Monday, so January `weekday` has that weekday.
  static DateTime _referenceDay(int weekday) => DateTime(2024, 1, weekday);
}
