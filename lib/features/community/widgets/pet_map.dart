import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart' as osm;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/widgets.dart';
import '../../../data/app_services.dart';
import '../../../services/walk_watch.dart';
import '../community_store.dart';
import 'common.dart';

/// A pet on the map: round photo ringed red (lost) or green (found).
class MapPin {
  const MapPin(this.pet, this.at, {this.onTap, this.size = 44});
  final LostPet pet;
  final LatLng at;
  final VoidCallback? onTap;
  final double size;
}

/// A shaded circle on the map (search area, "last seen around here").
class MapRing {
  const MapRing(this.centre, this.metres, this.color);
  final LatLng centre;
  final double metres;
  final Color color;
}

/// Moves the map from outside it ("Back to me", the report form's locate button).
class PetMapController {
  osm.MapController? _osm;

  void move(LatLng to, double zoom) {
    try {
      _osm?.move(to, zoom);
    } catch (_) {
      // the map isn't on screen yet
    }
  }

  void dispose() => _osm = null;
}

/// The Lost & found map: free OpenStreetMap streets, no account or key needed. The map is the only
/// thing Petlee loads from the internet; with no connection the drawn neighbourhood shows underneath.
class PetMap extends StatefulWidget {
  const PetMap({super.key, required this.centre, this.zoom = 14, this.pins = const [], this.rings = const [], this.me, this.controller, this.onMoved, this.interactive = true});
  final LatLng centre;
  final double zoom;
  final List<MapPin> pins;
  final List<MapRing> rings;
  final LatLng? me; // the blue "you" dot
  final PetMapController? controller;
  final void Function(LatLng centre)? onMoved;
  final bool interactive;

  static const tiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Opens the spot in Google Maps (the app if installed, otherwise the website).
  static Future<void> openInGoogleMaps(double lat, double lng) async {
    final q = Uri.encodeComponent('$lat,$lng');
    final ok = await launchUrl(Uri.parse('comgooglemaps://?q=$q&center=$q&zoom=16'), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok) await launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$q'), mode: LaunchMode.externalApplication);
  }

  @override
  State<PetMap> createState() => _PetMapState();
}

class _PetMapState extends State<PetMap> {
  late final osm.MapController _osm = osm.MapController();

  @override
  void initState() {
    super.initState();
    widget.controller?._osm = _osm;
  }

  @override
  void dispose() {
    if (widget.controller?._osm == _osm) widget.controller!._osm = null;
    _osm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [const MapArt(), _free(context)]);
  }

  Widget _free(BuildContext context) {
    final c = context.pp;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return osm.FlutterMap(
      mapController: _osm,
      options: osm.MapOptions(
        initialCenter: widget.centre,
        initialZoom: widget.zoom,
        minZoom: 4,
        maxZoom: 18,
        backgroundColor: Colors.transparent,
        interactionOptions: osm.InteractionOptions(flags: widget.interactive ? osm.InteractiveFlag.all & ~osm.InteractiveFlag.rotate : osm.InteractiveFlag.none),
        onPositionChanged: widget.onMoved == null ? null : (cam, gesture) => widget.onMoved!(cam.center),
      ),
      children: [
        osm.TileLayer(urlTemplate: PetMap.tiles, userAgentPackageName: 'com.bilalsandhu.pawpilot', tileBuilder: dark ? osm.darkModeTileBuilder : null),
        if (widget.rings.isNotEmpty)
          osm.CircleLayer(circles: [
            for (final r in widget.rings)
              osm.CircleMarker(point: r.centre, radius: r.metres, useRadiusInMeter: true, color: r.color.withValues(alpha: .1), borderColor: r.color.withValues(alpha: .55), borderStrokeWidth: 1.5),
          ]),
        if (widget.me != null)
          osm.MarkerLayer(markers: [
            osm.Marker(
              point: widget.me!,
              width: 22,
              height: 22,
              child: Container(
                decoration: BoxDecoration(
                  color: c.sky,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [BoxShadow(color: c.sky.withValues(alpha: .25), spreadRadius: 8)],
                ),
              ),
            ),
          ]),
        if (widget.pins.isNotEmpty)
          osm.MarkerLayer(markers: [
            for (final p in widget.pins)
              osm.Marker(
                point: p.at,
                width: p.size,
                height: p.size,
                child: PPTap(
                  onTap: p.onTap,
                  semanticLabel: '${p.pet.isLost ? 'Lost' : 'Found'}: ${p.pet.title}',
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: p.pet.isLost ? c.clay : c.moss, width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 14, spreadRadius: -6, offset: Offset(0, 6))],
                    ),
                    child: PetShot(name: p.pet.name, species: p.pet.species, spec: p.pet.avatar, photo: p.pet.photo, size: p.size - 6),
                  ),
                ),
              ),
          ]),
        Align(
          alignment: Alignment.bottomLeft,
          child: GestureDetector(
            onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
            child: Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: c.surface.withValues(alpha: .85), borderRadius: BorderRadius.circular(6)),
              child: Text('© OpenStreetMap', style: PPText.text(10, color: c.ink2)),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- shared helpers

/// Where the map starts: the phone's location if known, else home (walk check), else the region's main city.
LatLng mapCentre(AppServices app) {
  final s = app.community;
  if (s.mapLat != null && s.mapLng != null) return LatLng(s.mapLat!, s.mapLng!);
  final a = app.account;
  if (a.homeLat != null && a.homeLng != null) return LatLng(a.homeLat!, a.homeLng!);
  final r = CommunityStore.regionCentres[a.region] ?? CommunityStore.regionCentres['US']!;
  return LatLng(r.lat, r.lng);
}

/// Asks the phone where it is ("while using the app") and remembers it as the map centre.
Future<LatLng?> locateMe(BuildContext context) async {
  final store = context.appRead.community;
  final here = await WalkWatch.here(always: false);
  if (here == null) return null;
  store.setMapCentre(here.lat, here.lng);
  return LatLng(here.lat, here.lng);
}

/// Where a lost/found post sits on the map.
LatLng spotOf(LostPet l, LatLng centre) {
  final s = CommunityStore.spotOf(l, (lat: centre.latitude, lng: centre.longitude));
  return LatLng(s.lat, s.lng);
}

/// How far a post is from [centre], in km.
double distanceKm(LostPet l, LatLng centre) =>
    l.lat != null && l.lng != null ? CommunityStore.kmBetween(centre.latitude, centre.longitude, l.lat!, l.lng!) : l.distKm;

/// A zoom that fits a circle of [radiusKm] in a map [heightPx] tall, with a little room around it.
double zoomFor(double radiusKm, double lat, double heightPx) {
  final metresPerPx = radiusKm * 1000 * 2.4 / (heightPx <= 0 ? 220 : heightPx);
  final z = math.log(156543.03 * math.cos(lat * math.pi / 180) / metresPerPx) / math.ln2;
  return z.clamp(4.0, 17.0);
}

/// Small round button on a map ("my location", "expand").
class MapButton extends StatelessWidget {
  const MapButton({super.key, required this.icon, required this.label, required this.onTap});
  final String icon, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.pp;
    return PPTap(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line2)),
        child: Center(child: PPIcon(icon, size: 16, color: c.ink)),
      ),
    );
  }
}
