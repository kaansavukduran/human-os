/// What the app says above every page while a save waits for the disk
/// (S003, S002 review R-6): after [storageSlowAfter] "still saving", after
/// [storageGiveUpAfter] that saving stopped, that the last entry may or may
/// not be saved, and how to see what was kept. Nothing shows while saves
/// finish in the usual time.
library;

import 'package:flutter/material.dart';

import '../data/local/log_repository.dart' show storageGiveUpAfter;
import '../domain/ports/health_repository.dart';
import '../l10n/strings.dart';

class SaveStatusArea extends StatefulWidget {
  const SaveStatusArea({
    super.key,
    required this.watch,
    required this.child,
    this.giveUpAfter = storageGiveUpAfter,
  });

  /// The session's writes; null shows nothing (no session, or a store
  /// without a write queue).
  final StorageWriteWatch? watch;

  /// The wait named in the "stopped" text.
  final Duration giveUpAfter;

  final Widget child;

  @override
  State<SaveStatusArea> createState() => _SaveStatusAreaState();
}

class _SaveStatusAreaState extends State<SaveStatusArea> {
  @override
  void initState() {
    super.initState();
    widget.watch?.addListener(_changed);
  }

  @override
  void didUpdateWidget(SaveStatusArea old) {
    super.didUpdateWidget(old);
    if (!identical(old.watch, widget.watch)) {
      old.watch?.removeListener(_changed);
      widget.watch?.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.watch?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.watch?.value ?? StorageWriteState.idle;
    final banner = switch (state) {
      // A key being derived is not a wait for the disk (U052): the page
      // that asked for it says what is happening, nothing is said here.
      StorageWriteState.idle || StorageWriteState.preparingKey => null,
      StorageWriteState.slow => _Banner(
        key: const ValueKey('save-status-slow'),
        stopped: false,
        text: S.of(context).saveSlow,
      ),
      StorageWriteState.notResponding => _Banner(
        key: const ValueKey('save-status-stopped'),
        stopped: true,
        text: S.of(context).saveStopped(widget.giveUpAfter.inSeconds),
      ),
    };
    // The pages keep their state when the banner comes and goes: they sit
    // under a key of their own.
    return Column(
      children: [
        ?banner,
        Expanded(
          key: const ValueKey('save-status-pages'),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: banner != null,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({super.key, required this.stopped, required this.text});

  final bool stopped;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = stopped ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    return Material(
      color: stopped ? scheme.errorContainer : scheme.secondaryContainer,
      child: SafeArea(
        bottom: false,
        // At most 40 % of the screen, scrolled inside, so the page below
        // stays usable at any text size; the text is never made smaller.
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.4,
          ),
          child: SingleChildScrollView(
            key: const ValueKey('save-status-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Semantics(
              liveRegion: true,
              container: true,
              label: text,
              child: ExcludeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      stopped ? Icons.error_outline : Icons.hourglass_top,
                      color: fg,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        text,
                        key: const ValueKey('save-status-text'),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: fg),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
