import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Line icons ported from the design's `I` set (24x24, round caps). They draw in `currentColor`,
/// so pass a [color] (defaults to the surrounding icon/text colour).
///
///   PPIcon(PPIcons.back), PPIcon(PPIcons.pill, color: context.pp.tanText, size: 20)
class PPIcons {
  PPIcons._();

  static String _s(String d, {double w = 2, String fill = 'none'}) =>
      '<svg viewBox="0 0 24 24" fill="$fill" stroke="currentColor" stroke-width="$w" stroke-linecap="round" stroke-linejoin="round">$d</svg>';
  static String _f(String d) => '<svg viewBox="0 0 24 24" fill="currentColor" stroke="none">$d</svg>';

  static final back = _s('<path d="M15 5l-7 7 7 7"/>', w: 2.2);
  static final arrow = _s('<path d="M5 12h14M13 6l6 6-6 6"/>', w: 2.2);
  static final chev = _s('<path d="m9 6 6 6-6 6"/>', w: 2.2);
  static final down = _s('<path d="m6 9 6 6 6-6"/>', w: 2.4);
  static final check = _s('<path d="m5 12 5 5 9-10"/>', w: 3);
  static final close = _s('<path d="M6 6l12 12M18 6 6 18"/>', w: 2.6);
  static final plus = _s('<path d="M12 5v14M5 12h14"/>', w: 2.4);
  static final minus = _s('<path d="M5 12h14"/>', w: 2.4);
  static final bell = _s('<path d="M6 9a6 6 0 0 1 12 0c0 6 2.5 7.5 2.5 7.5h-17S6 15 6 9z"/><path d="M10 20a2 2 0 0 0 4 0"/>');
  static final camera = _s('<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>');
  static final send = _s('<path d="M12 19V5M5 12l7-7 7 7"/>', w: 2.4);
  static final pill = _s('<rect x="3" y="8.5" width="18" height="7" rx="3.5" transform="rotate(-35 12 12)"/><path d="m9.5 8.5 5 7"/>');
  static final walk = _s('<circle cx="13" cy="4.5" r="1.8"/><path d="m9 21 2.5-6 2.5 2v4M8 11l3-3 3 2 3 1M11.5 15 11 9"/>');
  static final shot = _s('<path d="m18 2 4 4M17 7l3-3M19 9 8.7 19.3a2 2 0 0 1-2.8 0l-1.2-1.2a2 2 0 0 1 0-2.8L15 5M9 11l4 4M5 19l-3 3"/>');
  static final clock = _s('<circle cx="12" cy="12" r="8"/><path d="M12 8v4l3 2"/>');
  static final aid = _s('<rect x="3" y="6" width="18" height="14" rx="3"/><path d="M9 6V4h6v2M12 10v6M9 13h6"/>', w: 2.2);
  static final food = _s('<path d="M4 12h16a8 8 0 0 1-16 0zM8 8c0-2 2-2 2-4M13 8c0-2 2-2 2-4"/>', w: 2.2);
  static final water = _s('<path d="M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z"/>');
  static final tag = _s('<path d="M3 12V4h8l10 10-8 8z"/><circle cx="7.5" cy="8.5" r="1.5"/>', w: 2.2);
  static final house = _s('<path d="M3 11 12 4l9 7M5 10v10h14V10"/><path d="M12 13c-1.5 0-3 2-3 3 0 .8.7 1.2 1.4 1.2.6 0 1-.3 1.6-.3s1 .3 1.6.3c.7 0 1.4-.4 1.4-1.2 0-1-1.5-3-3-3z"/>', w: 2.2);
  static final pulse = _s('<path d="M3 12h4l2-4 4 8 2-4h6"/>');
  static final receipt = _s('<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6M9 16h3"/>');
  static final plan = _s('<rect x="4" y="4" width="16" height="17" rx="3"/><path d="M8 2v4M16 2v4M8 11h8M8 15h5"/>');
  static final calendar = _s('<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/>');
  static final shield = _s('<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/><path d="m9 12 2 2 4-4"/>');
  static final msg = _s('<path d="M4 5h16v11H9l-5 4z"/>');
  static final heart = _s('<path d="M20.5 8.8c0-2.9-2.3-5-5-5-1.6 0-2.7.7-3.5 1.8C11.2 4.5 10.1 3.8 8.5 3.8c-2.7 0-5 2.1-5 5 0 5.2 8.5 11 8.5 11s8.5-5.8 8.5-11z"/>');
  static final heartFilled = _f('<path d="M20.5 8.8c0-2.9-2.3-5-5-5-1.6 0-2.7.7-3.5 1.8C11.2 4.5 10.1 3.8 8.5 3.8c-2.7 0-5 2.1-5 5 0 5.2 8.5 11 8.5 11s8.5-5.8 8.5-11z"/>');
  static final users = _s('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><circle cx="17" cy="9" r="2.5"/><path d="M16.5 14.2a5 5 0 0 1 5 5.3"/>', w: 2.2);
  static final globe = _s('<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>', w: 2.2);
  static final lock = _s('<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>', w: 2.2);
  static final edit = _s('<path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>', w: 2.2);
  static final share = _s('<path d="M12 3v12M7 8l5-5 5 5M5 14v5a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-5"/>');
  static final history = _s('<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5M12 7v5l3 2"/>');
  static final warn = _s('<path d="M12 3 2 21h20zM12 10v5M12 18h.01"/>', w: 2.4);
  static final search = _s('<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>', w: 2.2);
  static final moon = _s('<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>');
  static final sun = _s('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>');
  static final mail = _s('<rect x="3" y="5" width="18" height="14" rx="3"/><path d="m4 7 8 6 8-6"/>');
  static final photo = _s('<rect x="3" y="4" width="18" height="16" rx="3"/><circle cx="9" cy="10" r="2"/><path d="m21 16-5-5-8 9"/>');
  static final alarm = _s('<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2 2M5 3 2 6M19 3l3 3"/>', w: 2.2);
  static final thumb = _s('<path d="M7 10v11H3V10zM7 10l4-8a3 3 0 0 1 3 3v4h6a2 2 0 0 1 2 2.3l-1.4 8A2 2 0 0 1 18.6 21H7"/>');
  static final hand = _s('<path d="M9 11V5a2 2 0 0 1 4 0v5M13 10V8a2 2 0 0 1 4 0v4M17 11a2 2 0 0 1 4 0v3a7 7 0 0 1-7 7h-1a7 7 0 0 1-6-3.4L4 13.5a2 2 0 0 1 3.3-2.2L9 13"/>');
  static final cake = _s('<path d="M4 21h16M5 21v-7h14v7M8 14V9M12 14V9M16 14V9M8 6v.01M12 5v.01M16 6v.01"/>');
  static final card = _s('<rect x="3" y="6" width="18" height="13" rx="3"/><path d="M3 10h18M7 15h4"/>');
  static final star = _s('<path d="m12 3 2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>');
  static final pin = _s('<path d="M12 21s-7-6.3-7-12a7 7 0 0 1 14 0c0 5.7-7 12-7 12z"/><circle cx="12" cy="9" r="2.5"/>');
  static final phone = _s('<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2z"/>');
  static final file = _s('<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5"/>');
  static final trash = _s('<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>');
  static final download = _s('<path d="M12 3v12M7 10l5 5 5-5M5 19h14"/>');
  static final gear = _s('<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>');
  static final dice = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"><rect x="3.5" y="3.5" width="17" height="17" rx="4"/><g fill="currentColor" stroke="none"><circle cx="8.5" cy="8.5" r="1.3"/><circle cx="15.5" cy="15.5" r="1.3"/><circle cx="15.5" cy="8.5" r="1.3"/><circle cx="8.5" cy="15.5" r="1.3"/><circle cx="12" cy="12" r="1.3"/></g></svg>';
  static final paw = _f('<circle cx="6" cy="9" r="2"/><circle cx="10" cy="5.5" r="2"/><circle cx="14.5" cy="5.5" r="2"/><circle cx="18.5" cy="9" r="2"/><path d="M12 11c-3 0-6 4.3-6 6.6C6 19.4 7.5 20 9 20c1.3 0 2-.6 3-.6s1.7.6 3 .6c1.5 0 3-.6 3-2.4 0-2.3-3-6.6-6-6.6z"/>');
  static final poop = _s('<path d="M7 20h10a3 3 0 0 0 .6-5.9A2.6 2.6 0 0 0 15.4 10h-.2A2.8 2.8 0 0 0 12.5 6.3c0-1 .5-2 1.5-2.6-2.6-.3-4.4 1-4.4 3a2.6 2.6 0 0 0-1.3 3.4 2.6 2.6 0 0 0-1.8 4A3 3 0 0 0 7 20z"/>');
  static final pee = _s('<path d="M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z"/><path d="M9.5 14.5a2.5 2.5 0 0 0 2.5 2.5"/>');
  static final treat = _s('<path d="M7 4.5a2.5 2.5 0 0 1 4 2.4l2.1 2.1a2.5 2.5 0 1 1 3.4 3.4l-.1.1a2.5 2.5 0 1 1-3.4 3.4L10.9 13.8a2.5 2.5 0 1 1-2.4-4L7.4 8.7A2.5 2.5 0 0 1 7 4.5z" transform="rotate(45 12 12)"/>', w: 1.8);
  static final bone = '<svg viewBox="0 0 24 24"><path d="M7 4.5a2.5 2.5 0 0 1 4 2.4l2.1 2.1a2.5 2.5 0 1 1 3.4 3.4l-.1.1a2.5 2.5 0 1 1-3.4 3.4L10.9 13.8a2.5 2.5 0 1 1-2.4-4L7.4 8.7A2.5 2.5 0 0 1 7 4.5z" fill="#F5C04A" stroke="#B9861A" stroke-width="1.2" transform="rotate(45 12 12)"/></svg>';

  // Tab bar icons (filled when active)
  static const tabHome = '<path d="M3.5 10.5 12 3.5l8.5 7V19a1.5 1.5 0 0 1-1.5 1.5h-4v-6h-6v6H5A1.5 1.5 0 0 1 3.5 19z"/>';
  static const tabHealth = '<path d="M20.5 8.8c0-2.9-2.3-5-5-5-1.6 0-2.7.7-3.5 1.8C11.2 4.5 10.1 3.8 8.5 3.8c-2.7 0-5 2.1-5 5 0 5.2 8.5 11 8.5 11s8.5-5.8 8.5-11z"/>';
  static const tabMoney = '<rect x="3" y="6" width="18" height="14" rx="3"/><path d="M7 3.5h10" fill="none"/>';
  static const tabCommunity = '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0z"/><circle cx="17" cy="9" r="2.5"/>';
  static const tabAI = '<path d="M4 5.5A1.5 1.5 0 0 1 5.5 4h13A1.5 1.5 0 0 1 20 5.5v10a1.5 1.5 0 0 1-1.5 1.5H10l-4.5 3.5V17h0A1.5 1.5 0 0 1 4 15.5z"/>';
  static String tab(String d, {required bool filled}) =>
      '<svg viewBox="0 0 24 24" fill="${filled ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round">$d</svg>';
}

class PPIcon extends StatelessWidget {
  const PPIcon(this.svg, {super.key, this.size = 20, this.color, this.semanticLabel});
  final String svg;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? Colors.black;
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      theme: SvgTheme(currentColor: c),
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
