import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/avatar/avatar_catalog.dart';
import '../../../core/avatar/pet_cutout.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/pets_store.dart';
import '../health_store.dart';
import '../../../core/icons/line_icons.dart';

/// The pet the Health screens are showing (the app's active pet).
Pet? healthPet(BuildContext context) => context.app.pets.active;

/// Date picker in the app theme. Returns null when cancelled.
Future<DateTime?> pickDate(BuildContext context, DateTime initial, {DateTime? first, DateTime? last}) => showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first ?? DateTime(2000),
      lastDate: last ?? DateTime.now().add(const Duration(days: 365 * 5)),
    );

/// Time picker returning 'HH:mm'.
Future<String?> pickTime(BuildContext context, String? hhmm) async {
  final p = (hhmm ?? '08:00').split(':');
  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 8, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0));
  if (t == null) return null;
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// '19:00' → '7:00 PM'
String fmtHm(String? hhmm) {
  if (hhmm == null || !hhmm.contains(':')) return '';
  final p = hhmm.split(':');
  return Fmt.time(DateTime(2000, 1, 1, int.tryParse(p[0]) ?? 0, int.tryParse(p[1]) ?? 0));
}

/// "In 3 days", "Due today", "2 days overdue"
String dueLabel(int days) => days < 0
    ? '${-days} ${days == -1 ? 'day' : 'days'} overdue'
    : days == 0
        ? 'Due today'
        : days == 1
            ? 'Tomorrow'
            : 'In $days days';

/// "every month", "every 3 years" (lower case, for list subtitles).
String everyShort(int days) {
  if (days > 365 && days % 365 == 0) return 'every ${days ~/ 365} years';
  return everyLabel(days).toLowerCase();
}

/// Badge colours for a due date.
PPBadge dueBadge(BuildContext context, int days, {String? text}) {
  final t = text ?? (days < 0 ? 'Overdue' : days == 0 ? 'Today' : '$days ${days == 1 ? 'day' : 'days'}');
  if (days < 0) return PPBadge.urgent(context, t);
  if (days <= 7) return PPBadge.warn(context, t);
  return PPBadge.plain(context, t);
}

const _wd = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _mo = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "Friday, December 18, 2026"
String longDate(DateTime d) => '${_wd[d.weekday - 1]}, ${_mo[d.month - 1]} ${d.day}, ${d.year}';

/// "Every 3 years", "Every year", "Every 6 months" from a gap in days.
String intervalLabel(int days) {
  final years = (days / 365).round();
  if (years >= 1 && (days - years * 365).abs() <= 10) return years == 1 ? 'Every year' : 'Every $years years';
  final months = (days / 30.4).round();
  if (months >= 1) return months == 1 ? 'Every month' : 'Every $months months';
  return 'Every $days days';
}

/// Puts the cursor in the first text field under [key] (for the nav bar's edit button).
void focusFieldIn(GlobalKey key) {
  void visit(Element e) {
    if (e is StatefulElement && e.state is EditableTextState) {
      (e.state as EditableTextState).requestKeyboard();
      return;
    }
    e.visitChildElements(visit);
  }

  key.currentContext?.visitChildElements(visit);
}

/// Icon for a reminder in the design's set (scissors for nail trims, syringe for vaccines...).
String reminderIcon(Reminder r) => switch (r.kind) {
      'nail' => PPLineIcons.scissors,
      'vaccine' => PPLineIcons.syringe,
      'med' => PPLineIcons.pill,
      'flea' || 'heartworm' || 'worm' => PPLineIcons.shield,
      'dental' => PPLineIcons.brush,
      'checkup' => PPLineIcons.aid,
      _ => r.icon,
    };

/// Vertical space (the design's margins).
class Gap extends StatelessWidget {
  const Gap(this.size, {super.key});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(height: size);
}

/// Field label (design `.lbl`): 18 above, 8 below, optional grey note on the right.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional});
  final String text;
  final String? optional;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Row(children: [
        Expanded(child: Text(text, style: PPText.label.copyWith(color: c.ink2))),
        if (optional != null) Text(optional!, style: PPText.text(13, color: c.muted)),
      ]),
    );
  }
}

/// Section title (design `.sect`): 26 above, 12 below, optional small line under it and a link on the right.
class HealthSection extends StatelessWidget {
  const HealthSection(this.title, {super.key, this.subtitle, this.action, this.onAction, this.note});
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  final String? note; // plain grey text on the right (e.g. "Drag to reorder")

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 26, 2, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PPText.h3.copyWith(color: c.ink)),
            if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, style: PPText.xs.copyWith(color: c.muted))),
          ]),
        ),
        if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note!, style: PPText.xs.copyWith(color: c.muted))),
        if (action != null)
          PPTap(
            onTap: onAction,
            semanticLabel: action,
            minSize: 0,
            child: Padding(
              padding: const EdgeInsets.only(top: 3, left: 12),
              child: Text(action!, style: PPText.text(13, weight: 600, color: c.ink2).copyWith(decoration: TextDecoration.underline, decorationColor: c.ink3, decorationThickness: 1)),
            ),
          ),
      ]),
    );
  }
}

/// Card row with a title, a small line and a switch (design `.card.row` + `.tg`).
class ToggleCard extends StatelessWidget {
  const ToggleCard({super.key, required this.title, required this.subtitle, required this.value, required this.onChanged});
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: () => onChanged(!value),
      semanticLabel: title,
      haptic: false,
      child: PPCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: PPText.h4.copyWith(color: c.ink)),
              const SizedBox(height: 4),
              Text(subtitle, style: PPText.xs.copyWith(color: c.muted)),
            ]),
          ),
          const SizedBox(width: 12),
          PPSwitch(value: value, onChanged: onChanged),
        ]),
      ),
    );
  }
}

/// List row in the design's `.li` style: bare 24 pt icon, 15/600 title, 12.5 grey line.
class HealthRow extends StatelessWidget {
  const HealthRow({super.key, this.icon, this.iconColor, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.chevron = false, this.titleStyle, this.subtitleStyle});
  final String? icon;
  final Color? iconColor;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final lead = leading ?? (icon == null ? null : SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: PPIcon(icon!, size: 24, color: iconColor ?? c.ink))));
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 62),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          if (lead != null) ...[lead, const SizedBox(width: 12)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: titleStyle ?? PPText.text(15, weight: 600, color: c.ink).copyWith(letterSpacing: -.15)),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: subtitleStyle ?? PPText.text(12.5, height: 16.9, color: c.muted))),
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (chevron) ...[const SizedBox(width: 6), PPIcon(PPLineIcons.chev, size: 18, color: c.muted)],
        ]),
      ),
    );
    return onTap == null ? row : PPTap(onTap: onTap, semanticLabel: title, child: row);
  }
}

/// Pet pills (design `.petsw`): photo + name; the active pet is an ink pill. Shown with two or more pets.
class HealthPetSwitcher extends StatelessWidget {
  const HealthPetSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final pets = context.app.pets;
    if (pets.pets.length < 2) return const SizedBox.shrink();
    final c = context.pp;
    final active = pets.active?.id;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: [
        for (final p in pets.pets) ...[
          PPTap(
            onTap: () => context.appRead.pets.select(p.id),
            selected: p.id == active,
            semanticLabel: p.name,
            child: AnimatedContainer(
              duration: PPMotion.select,
              height: 44,
              padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
              decoration: BoxDecoration(
                color: p.id == active ? c.btn : c.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.id == active ? Colors.transparent : c.line),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                HealthPetPic(pet: p, size: 36),
                const SizedBox(width: 8),
                Text(p.name, style: PPText.text(14.5, weight: 700, color: p.id == active ? c.btnFg : c.ink)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ]),
    );
  }
}

/// A pet's round photo on its tint.
class HealthPetPic extends StatelessWidget {
  const HealthPetPic({super.key, required this.pet, this.size = 40});
  final Pet pet;
  final double size;
  @override
  Widget build(BuildContext context) => PetAvatar(
        spec: pet.avatar,
        photo: pet.photoPath,
        size: size,
        background: petTint(pet.species, name: pet.name, chosen: pet.photoBg),
        animate: false,
        label: pet.name,
      );
}

/// The pet's own face for a mood tile ('good' | 'meh' | 'sick'). Milo's sample photo has three expressions;
/// other photos are used as they are; pets without a photo get the drawn avatar with a matching mood.
class MoodFace extends StatelessWidget {
  const MoodFace({super.key, required this.pet, required this.mood, required this.background, this.size = 66, this.bare = false});
  final Pet pet;
  final String mood;
  final Color background;
  final double size;

  /// No tint circle: a cut-out photo stands on its own, other photos get radius-10 corners.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final photo = pet.photoPath;
    Widget? img;
    if (isAppPicture(photo)) {
      // the sample Milo photo has a picture per mood
      final path = photo == 'asset:assets/pets/milo.webp' && mood != 'good' ? 'asset:assets/pets/milo_$mood.webp' : photo!;
      if (bare) {
        return SizedBox(
          width: size,
          height: size,
          child: appPicture(path, fit: BoxFit.contain, alignment: Alignment.bottomCenter, cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round()),
        );
      }
      img = appPicture(path, fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: (size * 1.3 * MediaQuery.devicePixelRatioOf(context)).round());
    } else if (isCutout(photo) && File(photo!).existsSync()) {
      if (bare) {
        return SizedBox(
          width: size,
          height: size,
          child: Image.file(File(photo), fit: BoxFit.contain, alignment: Alignment.bottomCenter, cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(), gaplessPlayback: true),
        );
      }
      img = Image.file(File(photo), fit: BoxFit.cover, alignment: Alignment.topCenter, gaplessPlayback: true);
    } else if (photo != null && File(photo).existsSync()) {
      img = Image.file(File(photo), fit: BoxFit.cover, gaplessPlayback: true);
    }
    if (bare && img != null) {
      return ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: size, height: size, child: img));
    }
    if (img == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        clipBehavior: Clip.antiAlias,
        child: PetAvatar(spec: pet.avatar, size: size, background: null, mood: mood == 'good' ? 'happy' : mood == 'sick' ? 'sleepy' : 'calm', animate: false, label: pet.name),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      clipBehavior: Clip.antiAlias,
      child: Transform.translate(offset: Offset(0, size * .05), child: Transform.scale(scale: 1.22, child: img)),
    );
  }
}

/// Dashed rounded border (design `border: 1.5px dashed`).
class DashedBorder extends StatelessWidget {
  const DashedBorder({super.key, required this.child, required this.color, this.radius = 18, this.width = 1.5});
  final Widget child;
  final Color color;
  final double radius;
  final double width;
  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _DashPainter(color, radius, width), child: child);
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.radius, this.width);
  final Color color;
  final double radius, width;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(width / 2), Radius.circular(radius));
    final path = Path()..addRRect(r);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.color != color || o.radius != radius;
}

/// Small coloured square + label for chart legends.
class LegendDot extends StatelessWidget {
  const LegendDot({super.key, required this.color, required this.label, this.border});
  final Color color;
  final String label;
  final Color? border;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3), border: border == null ? null : Border.all(color: border!))),
        const SizedBox(width: 6),
        Text(label, style: PPText.xs.copyWith(color: context.pp.muted)),
      ]);
}

/// Sparkline (design `spark()`): a line with a dot on the last value.
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color, this.width = 130, this.height = 46});
  final List<double> values;
  final Color color;
  final double width, height;
  @override
  Widget build(BuildContext context) => values.length < 2
      ? SizedBox(width: width, height: height)
      : ExcludeSemantics(child: CustomPaint(size: Size(width, height), painter: _SparkPainter(values, color)));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.color);
  final List<double> v;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final lo = v.reduce(math.min), hi = v.reduce(math.max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    Offset at(int i) => Offset(i * size.width / (v.length - 1), size.height - 3 - (v[i] - lo) / span * (size.height - 6));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < v.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(v.length - 1), 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.v != v || o.color != color;
}

/// Weight line chart (design `lineChart()`): target band in moss tint, ink line, yolk dot on the selected
/// weigh-in with a dashed guide. Values are in the user's unit. With [interactive] the person can drag
/// across to read each weigh-in; the ink tag above shows the selected one.
class WeightChart extends StatefulWidget {
  const WeightChart({super.key, required this.points, required this.unit, this.target, this.height = 170, this.interactive = false});
  final List<(DateTime, double)> points;
  final String unit;
  final (double, double)? target;
  final double height;
  final bool interactive;

  @override
  State<WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<WeightChart> {
  int? _sel;

  void _pick(Offset pos, double width) {
    final n = widget.points.length;
    if (n < 2) return;
    final x0 = widget.points.first.$1.millisecondsSinceEpoch.toDouble();
    final x1 = widget.points.last.$1.millisecondsSinceEpoch.toDouble();
    final t = ((pos.dx - 8) / (width - 24)).clamp(0.0, 1.0) * (x1 - x0) + x0;
    var best = 0;
    for (var i = 1; i < n; i++) {
      if ((widget.points[i].$1.millisecondsSinceEpoch - t).abs() < (widget.points[best].$1.millisecondsSinceEpoch - t).abs()) best = i;
    }
    if (best != _sel) setState(() => _sel = best);
  }

  List<String> _months() {
    final pts = widget.points;
    final a = pts.first.$1, b = pts.last.$1;
    final months = <DateTime>[];
    var m = DateTime(a.year, a.month);
    while (!m.isAfter(DateTime(b.year, b.month))) {
      months.add(m);
      m = DateTime(m.year, m.month + 1);
    }
    if (months.length < 2) return [Fmt.date(a), Fmt.date(b)];
    final step = (months.length / 5).ceil();
    final picked = [for (var i = 0; i < months.length; i += step) months[i]];
    if (picked.last != months.last) picked.add(months.last);
    return picked.map((d) => Fmt.monthName(d.month)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final pts = widget.points;
    if (pts.length < 2) {
      return SizedBox(height: widget.height, child: Center(child: Text('Add two weights to see a trend.', style: PPText.xs.copyWith(color: c.muted))));
    }
    final label = 'Weight from ${pts.first.$2.toStringAsFixed(1)} to ${pts.last.$2.toStringAsFixed(1)} ${widget.unit} between ${Fmt.date(pts.first.$1)} and ${Fmt.date(pts.last.$1)}.';
    final reduced = PPMotion.reduced(context);
    final sel = _sel ?? pts.length - 1;
    return Semantics(
      label: label,
      child: LayoutBuilder(builder: (context, box) {
        final chart = TweenAnimationBuilder<double>(
          tween: Tween(begin: reduced ? 1 : 0, end: 1),
          duration: PPMotion.draw,
          curve: PPMotion.drawCurve,
          builder: (_, v, _) => CustomPaint(
            size: Size(box.maxWidth, widget.height),
            painter: _WeightPainter(points: pts, target: widget.target, progress: v, selected: sel, ink: c.ink, band: c.mossT, bandText: c.moss, unit: widget.unit),
          ),
        );
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.interactive)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                PPBadge.ink(context, '${pts[sel].$2.toStringAsFixed(2)} ${widget.unit} · ${Fmt.dayLabel(pts[sel].$1)}'),
                const SizedBox(width: 8),
                Expanded(child: Text('Drag to see each weigh-in', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: PPText.xs.copyWith(color: c.muted))),
              ]),
            ),
          widget.interactive
              ? GestureDetector(
                  onHorizontalDragStart: (d) => _pick(d.localPosition, box.maxWidth),
                  onHorizontalDragUpdate: (d) => _pick(d.localPosition, box.maxWidth),
                  onTapDown: (d) => _pick(d.localPosition, box.maxWidth),
                  child: chart,
                )
              : chart,
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final m in _months()) Text(m, style: PPText.xs.copyWith(color: c.muted))]),
        ]);
      }),
    );
  }
}

class _WeightPainter extends CustomPainter {
  _WeightPainter({required this.points, required this.target, required this.progress, required this.selected, required this.ink, required this.band, required this.bandText, required this.unit});
  final List<(DateTime, double)> points;
  final (double, double)? target;
  final double progress;
  final int selected;
  final Color ink, band, bandText;
  final String unit;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    var lo = points.map((p) => p.$2).reduce(math.min);
    var hi = points.map((p) => p.$2).reduce(math.max);
    if (target != null) {
      lo = math.min(lo, target!.$1);
      hi = math.max(hi, target!.$2);
    }
    final pad = math.max((hi - lo) * .13, .2);
    lo -= pad;
    hi += pad;
    final x0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final x1 = math.max(points.last.$1.millisecondsSinceEpoch.toDouble(), x0 + 1);
    double yOf(double v) => h - 14 - (v - lo) / (hi - lo) * (h - 30);
    Offset at(int i) => Offset(8 + (points[i].$1.millisecondsSinceEpoch - x0) / (x1 - x0) * (w - 24), yOf(points[i].$2));

    if (target != null) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0, yOf(target!.$2), w, yOf(target!.$1)), const Radius.circular(6)), Paint()..color = band);
      final tp = TextPainter(
        text: TextSpan(text: 'Target ${_n(target!.$1)}–${_n(target!.$2)} $unit', style: PPText.text(10, weight: 600, color: bandText)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(6, yOf(target!.$2) - tp.height - 3));
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    final last = at(points.length - 1);
    final fill = Path.from(path)
      ..lineTo(last.dx, h - 14)
      ..lineTo(at(0).dx, h - 14)
      ..close();
    canvas.drawPath(fill, Paint()..color = ink.withValues(alpha: .05 * progress));
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    if (progress < 1) return;
    final p = at(selected);
    final dash = Paint()
      ..color = ink.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (var y = 6.0; y < h - 14; y += 7) {
      canvas.drawLine(Offset(p.dx, y), Offset(p.dx, math.min(y + 3, h - 14)), dash);
    }
    canvas.drawCircle(p, 6.5, Paint()..color = PPColors.yolk);
    canvas.drawCircle(
      p,
      6.5,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  bool shouldRepaint(_WeightPainter o) => o.progress != progress || o.selected != selected || o.points != points || o.ink != ink || o.band != band;
}

/// Weight entries converted to the user's unit for [WeightChart].
List<(DateTime, double)> weightPoints(HealthStore h, String petId, String unit, {int? days}) {
  final since = days == null ? null : DateTime.now().subtract(Duration(days: days));
  return h.weights(petId).where((w) => since == null || w.date.isAfter(since)).map((w) => (w.date, Fmt.fromKg(w.kg, unit))).toList();
}

(double, double)? targetInUnit(HealthStore h, String petId, String unit) {
  final t = h.target(petId);
  return t == null ? null : (Fmt.fromKg(t.$1, unit), Fmt.fromKg(t.$2, unit));
}

/// 'ok' (in range), 'below', 'above', or null without a target.
String? weightStatus(HealthStore h, String petId) {
  final kg = h.latestWeight(petId), t = h.target(petId);
  if (kg == null || t == null) return null;
  if (kg < t.$1) return 'below';
  if (kg > t.$2) return 'above';
  return 'ok';
}

/// "Healthy range" / "Above target" / "Below target" badge, or null without a target.
Widget? weightBadge(BuildContext context, HealthStore h, String petId, {double height = 24}) {
  final c = context.pp;
  return switch (weightStatus(h, petId)) {
    'ok' => PPBadge('Healthy range', icon: PPLineIcons.check, background: c.mossT, color: c.moss, height: height),
    'below' => PPBadge('Below target', background: c.amberT, color: c.amber, height: height),
    'above' => PPBadge('Above target', background: c.amberT, color: c.amber, height: height),
    _ => null,
  };
}
