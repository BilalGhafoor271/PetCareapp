import 'dart:io';

import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/avatar/avatar_spec.dart';
import '../../../core/avatar/pet_avatar.dart';
import '../../../core/avatar/sample_photos.dart';
import '../../../core/format.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../data/repo.dart';
import '../community_store.dart';

export 'safety.dart' show CommunitySafety, showReportSheet;
import '../../../core/line_icons.dart';

/// Route argument as a String (empty when missing).
String routeArg(BuildContext context) => (ModalRoute.of(context)?.settings.arguments as String?) ?? '';

/// "0.8 km" or "0.5 mi" in the user's region unit.
String distLabel(BuildContext context, double km) {
  if (km <= 0) return 'Near you';
  final mi = context.app.region.distanceUnit == 'mi';
  final v = mi ? km * 0.621371 : km;
  return '${v.toStringAsFixed(1)} ${mi ? 'mi' : 'km'}';
}

String speciesLabel(String s) => switch (s) { 'dog' => 'Dog', 'cat' => 'Cat', 'rabbit' => 'Rabbit', 'guinea' => 'Guinea pig', 'hamster' => 'Hamster', 'ferret' => 'Ferret', _ => 'Pet' };

// ------------------------------------------------------------------ time

/// "36 min", "2 h", "3 d" (design style), or a date after a week.
String agoShort(DateTime d) {
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 1) return 'just now';
  if (m < 60) return '$m min';
  if (m < 60 * 24) return '${m ~/ 60} h';
  if (m < 60 * 24 * 7) return '${m ~/ (60 * 24)} d';
  return Fmt.date(d);
}

/// "2 h ago", "1 d ago", "just now", or a date after a week.
String agoLong(DateTime d) {
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 1 || m >= 60 * 24 * 7) return agoShort(d);
  return '${agoShort(d)} ago';
}

/// Sightings are more precise: "about an hour ago", "1 h 40 min ago".
String agoExact(DateTime d) {
  final m = DateTime.now().difference(d).inMinutes;
  if (m >= 45 && m < 75) return 'about an hour ago';
  if (m >= 75 && m < 180 && m % 60 >= 5) return '${m ~/ 60} h ${m % 60} min ago';
  return agoLong(d);
}

// ------------------------------------------------------------------ pet photos

/// Photo for another person's pet (sample photos by name; small pets fall back to their species photo).
String? communityPetPhoto(String name, String species) {
  final hit = samplePetPhoto(name, species: species);
  if (hit != null) return hit.$1;
  final key = switch (species) { 'hamster' => 'hamster', 'guinea' => 'guinea pig', 'ferret' => 'ferret', _ => null };
  return key == null ? null : samplePetPhoto(key)?.$1;
}

/// A pet's photo in the design's three shapes (`petSVG`):
///  - a circle on its tint ([radius] null),
///  - a rounded square / rectangle on its tint ([radius] set),
///  - the bare cut-out fading out at the bottom, for big hero cards ([tint] false).
/// [photo] is a photo on this phone (or 'asset:…'); without one a sample photo for [name] is used, else the cartoon.
/// With [size] null the picture fills its parent.
class PetShot extends StatelessWidget {
  const PetShot({super.key, required this.name, this.species = 'dog', this.spec, this.photo, this.size, this.radius, this.tint = true, this.tintColor, this.label});
  final String name;
  final String species;
  final AvatarSpec? spec;
  final String? photo;
  final double? size;
  final double? radius;
  final bool tint;
  final String? tintColor;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final src = photo ?? communityPetPhoto(name, species);
    final bg = tintColor ?? (photo == null ? (samplePetPhoto(name, species: species)?.$2 ?? petTint(species)) : petTint(species, name: name));
    final av = spec ?? AvatarSpec.forSpecies(species);
    if (tint && radius == null && size != null) {
      return PetAvatar(spec: av, photo: src, size: size!, background: bg, animate: false, label: label ?? name);
    }
    Widget pic(double w, double h) {
      if (!tint) {
        if (src != null && src.startsWith('asset:')) {
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Color(0x00FFFFFF)], stops: [0, .72, 1]).createShader(r),
            child: Image.asset(src.substring(6), width: w, height: h, fit: BoxFit.contain, alignment: Alignment.bottomCenter, cacheWidth: (w * MediaQuery.devicePixelRatioOf(context)).round()),
          );
        }
        if (src != null && File(src).existsSync()) {
          return ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.file(File(src), width: w, height: h, fit: BoxFit.cover));
        }
        return Center(child: PetAvatar(spec: av, size: w < h ? w : h, background: null, label: label ?? name));
      }
      final Widget inner;
      if (src != null && src.startsWith('asset:')) {
        inner = Padding(
          padding: EdgeInsets.fromLTRB(w * 4 / 120, h * 9 / 120, w * 4 / 120, 0),
          child: Image.asset(src.substring(6), fit: BoxFit.contain, alignment: Alignment.bottomCenter, cacheWidth: (w * MediaQuery.devicePixelRatioOf(context)).round()),
        );
      } else if (src != null && File(src).existsSync()) {
        inner = Image.file(File(src), fit: BoxFit.cover, width: w, height: h);
      } else {
        inner = Center(child: PetAvatar(spec: av, size: (w < h ? w : h) * .9, background: null, animate: false, label: label ?? name));
      }
      return Container(
        width: w,
        height: h,
        decoration: BoxDecoration(color: hexColor(bg), borderRadius: BorderRadius.circular(radius ?? w / 2)),
        clipBehavior: Clip.antiAlias,
        child: inner,
      );
    }

    final child = size != null ? pic(size!, size!) : LayoutBuilder(builder: (_, b) => pic(b.maxWidth, b.maxHeight.isFinite ? b.maxHeight : b.maxWidth));
    return Semantics(image: true, label: label ?? name, child: child);
  }
}

// ------------------------------------------------------------------ map

/// The stylised neighbourhood map from the design (`mapSVG`), in the theme's map colours.
class MapArt extends StatelessWidget {
  const MapArt({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return CustomPaint(painter: _MapPainter(c.mapLand, c.mapRoad, c.mapPark, c.mapWater, c.muted), size: Size.infinite);
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.land, this.road, this.park, this.water, this.label);
  final Color land, road, park, water, label;

  @override
  void paint(Canvas canvas, Size s) {
    // viewBox 0 0 350 220, "xMidYMid slice"
    final k = (s.width / 350) > (s.height / 220) ? s.width / 350 : s.height / 220;
    canvas.save();
    canvas.clipRect(Offset.zero & s);
    canvas.translate((s.width - 350 * k) / 2, (s.height - 220 * k) / 2);
    canvas.scale(k);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 350, 220), Paint()..color = land);
    final w = Path()
      ..moveTo(0, 170)
      ..cubicTo(60, 160, 90, 190, 150, 182)
      ..cubicTo(210, 174, 260, 150, 350, 166)
      ..lineTo(350, 220)
      ..lineTo(0, 220)
      ..close();
    canvas.drawPath(w, Paint()..color = water);
    final p = Paint()..color = park;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(22, 22, 84, 56), const Radius.circular(10)), p);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(214, 96, 70, 44), const Radius.circular(10)), p);
    Paint r(double width) => Paint()
      ..color = road
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    canvas.drawLine(const Offset(-10, 96), const Offset(360, 70), r(13));
    canvas.drawLine(const Offset(150, -10), const Offset(176, 230), r(13));
    canvas.drawLine(const Offset(-10, 150), const Offset(190, 128), r(7));
    canvas.drawPath(Path()..moveTo(250, -10)..cubicTo(240, 60, 300, 120, 290, 230), r(7));
    canvas.drawLine(const Offset(60, -10), const Offset(74, 160), r(5));
    canvas.drawLine(const Offset(180, 40), const Offset(350, 20), r(5));
    void text(String t, Offset at, double angle) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: 'Figtree', fontSize: 8, fontWeight: FontWeight.w600, fontVariations: const [FontVariation('wght', 600)], color: label)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      tp.paint(canvas, Offset(0, -tp.height * .8));
      canvas.restore();
    }

    text('OAK STREET', const Offset(190, 62), -4 * 3.14159265 / 180);
    text('OAK PARK', const Offset(30, 16), 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.land != land || old.road != road || old.label != label;
}

// ------------------------------------------------------------------ small pieces

/// "Lost" / "Found" / "Reunited" tag.
Widget lostBadge(BuildContext context, LostPet l) {
  final c = context.pp;
  if (!l.open) return CommTag('Reunited', background: c.mossT, color: c.moss);
  return l.isLost ? CommTag('Lost', background: c.clayT, color: c.clay) : CommTag('Found', background: c.mossT, color: c.moss);
}

/// Small tag at radius 6 (the unslop `.tag`): 12.5 pt, weight 600. Plain by default.
class CommTag extends StatelessWidget {
  const CommTag(this.text, {super.key, this.background, this.color});
  final String text;
  final Color? background;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background ?? c.soft, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: PPText.text(12.5, weight: 600, height: 16, color: color ?? c.ink2), maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

/// Choice chip at radius 10 (the unslop `.tabs4 div`): ink fill when selected, surface with a hairline otherwise.
class CommChip extends StatelessWidget {
  const CommChip(this.label, {super.key, required this.selected, required this.onTap, this.icon, this.height = 38});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? icon;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    final fg = selected ? c.btnFg : c.ink2;
    return PPTap(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: PPMotion.select,
        curve: PPMotion.spring,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? c.btn : c.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? c.btn : c.line2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[PPIcon(icon!, size: 16, color: fg), const SizedBox(width: 6)],
          Flexible(child: Text(label, style: PPText.text(14.5, weight: 500, color: fg), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}

/// Square icon button at radius 14 with a hairline (the unslop `.iconbtn`); [dot] adds a small clay dot.
class CommIconButton extends StatelessWidget {
  const CommIconButton(this.icon, {super.key, required this.label, required this.onTap, this.dot = false, this.size = 40, this.color});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool dot;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line2)),
        child: Stack(alignment: Alignment.center, children: [
          PPIcon(icon, size: 20, color: color ?? c.ink2),
          if (dot) Positioned(top: 9, right: 10, child: Container(width: 6, height: 6, decoration: BoxDecoration(color: c.clay, shape: BoxShape.circle))),
        ]),
      ),
    );
  }
}

/// Plain card for the community tab: surface, radius 20, hairline.
class CommCard extends StatelessWidget {
  const CommCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.semanticLabel});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;
  @override
  Widget build(BuildContext context) => PPCard(radius: 20, padding: padding, onTap: onTap, semanticLabel: semanticLabel, child: child);
}

/// Card title: Figtree 15 pt, weight 600.
TextStyle commName(BuildContext context) => PPText.text(15, weight: 600, height: 20, color: context.pp.ink);

/// Muted one-line caption: 13 pt.
TextStyle commSub(BuildContext context) => PPText.text(13, weight: 400, height: 18, color: context.pp.muted);

/// Tick tag ("✓ Vaccinated") used on listings.
class TickTag extends StatelessWidget {
  const TickTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => PPBadge(text, background: context.pp.mossT, color: context.pp.moss, icon: PPLineIcons.check, height: 28);
}

/// Underlined small link ("Report this listing", "+ Report").
class PPLink extends StatelessWidget {
  const PPLink(this.text, {super.key, required this.onTap, this.size = 12});
  final String text;
  final VoidCallback onTap;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: text,
      child: Center(
        widthFactor: 1,
        child: Text(text, style: PPText.text(size, weight: 600, color: c.ink).copyWith(decoration: TextDecoration.underline, decorationColor: c.line2)),
      ),
    );
  }
}

/// Design `.empty-photo`: dashed drop zone with a camera icon.
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, this.height = 120});
  final Widget child;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return CustomPaint(
      painter: _DashPainter(c.line2),
      child: SizedBox(height: height, width: double.infinity, child: Center(child: child)),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(22)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

// ------------------------------------------------------------------ share

Future<void> shareText(String text, {String? subject}) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

// ------------------------------------------------------------------ report


/// Design `.chips.scroll`: a row that scrolls sideways and runs to the screen edges (the page has 20 pt padding).
class EdgeScroll extends StatelessWidget {
  const EdgeScroll({super.key, required this.children, this.gap = 8});
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, b) => OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          minWidth: b.maxWidth + 40,
          maxWidth: b.maxWidth + 40,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(width: gap), children[i]],
              ]),
            ),
          ),
        ),
      );
}

/// Section title row (unslop `.sec`): Bricolage 20 / 600 title, a plain muted action on the right.
class Sect extends StatelessWidget {
  const Sect(this.title, {super.key, this.action, this.onAction, this.trailing, this.top = 26});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  final double top;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return Padding(
      padding: EdgeInsets.fromLTRB(0, top, 0, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Text(title, style: PPText.display(20, weight: 600, spacing: -0.2, color: c.ink))),
        ?trailing,
        if (trailing == null && action != null)
          PPTap(
            onTap: onAction,
            semanticLabel: action,
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(action!, style: PPText.text(14, weight: 500, color: c.ink2))),
          ),
      ]),
    );
  }
}

/// "2,400"
String thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

// ------------------------------------------------------------------ photos

/// Take or choose a photo for a post or a found-pet report. It is resized and copied into the app's own
/// folder, so it stays on this phone. Returns the file path, or null when cancelled.
Future<String?> pickCommunityPhoto(BuildContext context) async {
  final source = await showPPSheet<ImageSource>(context, title: 'Add a photo', builder: (ctx) {
    final c = ctx.pp;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PPGroup(children: [
        PPListRow(leading: PPIconBox(PPLineIcons.camera, background: c.soft, color: c.ink), title: 'Take a photo', onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        PPListRow(leading: PPIconBox(PPLineIcons.image, background: c.soft, color: c.ink), title: 'Choose from photos', onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
      ]),
      const SizedBox(height: 10),
      Text('The photo stays on this phone.', style: PPText.xs.copyWith(color: c.muted), textAlign: TextAlign.center),
    ]);
  });
  if (source == null) return null;
  try {
    final x = await ImagePicker().pickImage(source: source, maxWidth: 1400, maxHeight: 1400, imageQuality: 85);
    if (x == null) return null;
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/community_photos');
    await dir.create(recursive: true);
    final ext = x.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final dest = '${dir.path}/${newId('ph')}.$ext';
    await File(x.path).copy(dest);
    return dest;
  } catch (_) {
    if (context.mounted) toastPP(context, source == ImageSource.camera ? 'Could not open the camera.' : 'Could not open your photos.');
    return null;
  }
}
