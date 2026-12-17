import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'chat_hub.dart';
import 'screens/community_screens.dart' show JoinArgs;

/// Community invite links (`petlee://join/<token>`) tapped on this phone. [start] listens from app
/// launch; the token waits in [pending] until the user is signed in and [InviteLinkOpener] opens
/// "Join community" for it.
class InviteLinks {
  InviteLinks._();
  static final instance = InviteLinks._();

  final pending = ValueNotifier<String?>(null);
  StreamSubscription<Uri>? _sub;

  void start() {
    if (_sub != null) return;
    try {
      // uriLinkStream also delivers the link that launched the app
      _sub = AppLinks().uriLinkStream.listen(_take, onError: (_) {});
    } catch (_) {
      // no plugin (tests, desktop): links simply aren't handled
    }
  }

  void _take(Uri uri) {
    final token = ChatHub.tokenIn(uri.toString());
    if (token != null) pending.value = token;
  }
}

/// Wraps the signed-in app: opens "Join community" when an invite link arrives.
class InviteLinkOpener extends StatefulWidget {
  const InviteLinkOpener({super.key, required this.child});
  final Widget child;
  @override
  State<InviteLinkOpener> createState() => _InviteLinkOpenerState();
}

class _InviteLinkOpenerState extends State<InviteLinkOpener> {
  final _links = InviteLinks.instance;

  @override
  void initState() {
    super.initState();
    _links.pending.addListener(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    _links.pending.removeListener(_open);
    super.dispose();
  }

  void _open() {
    final token = _links.pending.value;
    if (token == null || !mounted) return;
    _links.pending.value = null;
    Navigator.of(context).pushNamed(Routes.joinCommunity, arguments: JoinArgs(token: token));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
