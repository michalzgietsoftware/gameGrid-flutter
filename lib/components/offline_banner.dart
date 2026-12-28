import 'package:flutter/material.dart';

import '../controllers/connectivity_controller.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Strip shown above the whole app while the backend cannot be reached (S52).
///
/// Mounted once at the app root, above the navigator, so it covers no app bar action and no page
/// content is hidden behind it: the content moves down. Nothing is built while online. The text is
/// a live region, so a screen reader announces it when it appears. It wraps at large text scales.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.connectivity});

  final ConnectivityController connectivity;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: connectivity,
      builder: (context, _) {
        if (!connectivity.isOffline) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context);
        final scheme = Theme.of(context).colorScheme;
        final textColor = scheme.onSecondaryContainer;
        return Semantics(
          liveRegion: true,
          child: Material(
            color: scheme.secondaryContainer,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Icon(Icons.cloud_off_outlined, color: textColor),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        l10n.offlineBanner,
                        style: TextStyle(color: textColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Lays out the app root: the banner on top, the navigator below it (S52).
///
/// The banner's SafeArea already covers the status bar while offline, so the content below drops
/// its top padding then: Scaffolds and AppBars must not add that inset a second time. The frame also
/// pauses the probes while the app is not resumed (hidden web tab, background) and resumes them with
/// one probe at once.
class ConnectivityFrame extends StatefulWidget {
  const ConnectivityFrame({
    super.key,
    required this.connectivity,
    required this.child,
    this.onResumed,
  });

  final ConnectivityController connectivity;

  /// The navigator (or any app content).
  final Widget child;

  /// Runs on every return to the foreground (S138: the account roles are read again).
  final VoidCallback? onResumed;

  @override
  State<ConnectivityFrame> createState() => _ConnectivityFrameState();
}

class _ConnectivityFrameState extends State<ConnectivityFrame>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Flutter web reports a background tab as `hidden`, so anything but `resumed` pauses.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.connectivity.resume();
      widget.onResumed?.call();
    } else {
      widget.connectivity.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectivity = widget.connectivity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OfflineBanner(connectivity: connectivity),
        Expanded(
          child: ListenableBuilder(
            listenable: connectivity,
            child: widget.child,
            builder: (context, child) => MediaQuery.removePadding(
              context: context,
              removeTop: connectivity.isOffline,
              child: child!,
            ),
          ),
        ),
      ],
    );
  }
}
