import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/local/sealed_preferences.dart';
import '../domain/settings/appearance.dart';

/// The person's appearance choices, changed on the Settings page and saved
/// through [store]. A failed save keeps the change for this session.
class AppearanceController extends ValueNotifier<AppearanceSettings> {
  AppearanceController(
    this.store, [
    super.initial = const AppearanceSettings(),
  ]);

  AppearanceStore store;

  /// True when the last save failed (shown on the Settings page).
  bool saveFailed = false;

  Future<void> visit(DiscoveryStep step) => update(value.visit(step));

  /// Switches to the preferences sealed in a just-opened vault (U018): saved
  /// choices are applied; with none saved yet, the choices of this session
  /// (for example from the introduction) are saved; a file that cannot be
  /// read is left as it is (until a choice is changed) and this session's
  /// choices stay on screen.
  ///
  /// A choice changed while the file was being read wins over the file
  /// (R005).
  ///
  /// The read waits in the same queue as the saves (S004, W001 review
  /// F-6): it starts only after every save started before it has ended,
  /// and a save started during it waits until it has ended. So no save
  /// renames over the file while the read holds it open (Windows refuses
  /// that, which showed "may not be saved" right after unlock), and a
  /// read never blocks a save's rename into place or sees the file from
  /// before a save started earlier.
  ///
  /// A save that hangs delays the read too: the adopted vault's choices
  /// apply only once it ends. If the app lock detaches the store, or
  /// another vault is adopted, before the read ends, the read is stale and
  /// neither applies nor saves anything.
  Future<void> adopt(SealedAppearanceStore next) async {
    store = next;
    final before = value;
    final loading = _saving.then((_) => next.load());
    _saving = loading.then<void>((_) {}, onError: (Object _) {});
    final saved = await loading;
    // Detached by the app lock, or another vault adopted meanwhile: this
    // read is stale and must neither apply nor save anything.
    if (!identical(store, next)) return;
    final changedMeanwhile = value != before;
    switch (next.state) {
      case SealedPreferencesState.readable when !changedMeanwhile:
        value = saved.copyWith(firstRunDone: true);
      case SealedPreferencesState.none:
      case SealedPreferencesState.readable:
        await _save(value);
      case SealedPreferencesState.unusable || SealedPreferencesState.unknown:
        break;
    }
    notifyListeners();
  }

  Future<void> update(AppearanceSettings next) async {
    if (next == value) return;
    final failedBefore = saveFailed;
    // Setting the value notifies once; a second notify follows only when
    // the save outcome shown on the Settings page changed.
    value = next;
    await _save(next);
    if (saveFailed != failedBefore) notifyListeners();
  }

  /// Every save started so far, and the read of an adopted vault's
  /// preferences, has finished (or failed).
  Future<void> get pendingSaves => _saving;

  /// Stops saving to [store] (the app lock closed the vault whose key
  /// sealed it, G-36): the choices on screen stay, later changes are kept
  /// for this session only, and the next opened vault's store is adopted.
  void detachStore() => store = MemoryAppearanceStore(value);

  /// Saves run one after another, so two quick changes never write the same
  /// file at once; the last change is the one kept (R005). An adopted
  /// store's read runs in the same queue (S004).
  Future<void> _saving = Future<void>.value();

  Future<void> _save(AppearanceSettings settings) {
    final target = store;
    final run = _saving.then((_) async {
      try {
        await target.save(settings);
        saveFailed = false;
      } catch (_) {
        saveFailed = true;
      }
    });
    _saving = run;
    return run;
  }
}

/// The parts of the settings a widget can depend on alone (U031-S4), so a
/// change rebuilds only what shows it. [AppearanceScope.maybeOf] still
/// depends on every part.
enum AppearanceAspect {
  /// Units, date order and clock: how values and times are written
  /// ([S.of] depends on this).
  display,

  /// What Today shows and in which order: hidden sections, check-ins or
  /// measurements first, and the discovery card.
  todayLayout,

  /// Which measurement tiles show, in which order, and whether "More
  /// measurements" is open.
  tiles,

  /// Whether the number pad starts open.
  pad,

  /// Whether Aion is shown.
  aion,

  /// Which area introductions are closed.
  explained,

  /// The discovery steps taken, and whether discovery is on.
  discovery,
}

bool _aspectChanged(
  AppearanceAspect aspect,
  AppearanceSettings a,
  AppearanceSettings b,
) => switch (aspect) {
  AppearanceAspect.display =>
    a.units != b.units || a.dateOrder != b.dateOrder || a.clock != b.clock,
  AppearanceAspect.todayLayout =>
    !setEquals(a.hiddenSections, b.hiddenSections) ||
        a.checkInsFirst != b.checkInsFirst ||
        a.measurementsFirst != b.measurementsFirst ||
        a.discoveryEnabled != b.discoveryEnabled,
  AppearanceAspect.tiles =>
    !listEquals(a.tileOrder, b.tileOrder) ||
        !setEquals(a.hiddenTiles, b.hiddenTiles) ||
        a.moreMeasurementsOpen != b.moreMeasurementsOpen,
  AppearanceAspect.pad => a.padOpen != b.padOpen,
  AppearanceAspect.aion => a.showAion != b.showAion,
  AppearanceAspect.explained => !setEquals(a.explainedAreas, b.explainedAreas),
  AppearanceAspect.discovery =>
    a.discoveryEnabled != b.discoveryEnabled ||
        !setEquals(a.discovered, b.discovered),
};

/// Provides the [AppearanceController] below it. Widgets that read one
/// part of the settings depend on that [AppearanceAspect] only.
class AppearanceScope extends StatefulWidget {
  const AppearanceScope({
    super.key,
    required this.controller,
    required this.child,
  });

  final AppearanceController controller;
  final Widget child;

  /// The controller, depending on every change (including the save
  /// outcome shown on the Settings page).
  static AppearanceController? maybeOf(BuildContext context) =>
      InheritedModel.inheritFrom<_AppearanceModel>(context)?.controller;

  /// The controller without depending on it: for callbacks and one-off
  /// reads that must not rebuild the caller.
  static AppearanceController? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_AppearanceModel>()?.controller;

  /// The current settings, depending only on [aspect]; null without a
  /// scope.
  static AppearanceSettings? watch(
    BuildContext context,
    AppearanceAspect aspect,
  ) => InheritedModel.inheritFrom<_AppearanceModel>(
    context,
    aspect: aspect,
  )?.settings;

  @override
  State<AppearanceScope> createState() => _AppearanceScopeState();
}

class _AppearanceScopeState extends State<AppearanceScope> {
  /// Counts notifications, so a notify without a new value (the save
  /// outcome) still reaches the widgets that depend on everything.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(AppearanceScope old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() => _generation++);

  @override
  Widget build(BuildContext context) => _AppearanceModel(
    controller: widget.controller,
    settings: widget.controller.value,
    generation: _generation,
    child: widget.child,
  );
}

class _AppearanceModel extends InheritedModel<AppearanceAspect> {
  const _AppearanceModel({
    required this.controller,
    required this.settings,
    required this.generation,
    required super.child,
  });

  final AppearanceController controller;
  final AppearanceSettings settings;
  final int generation;

  @override
  bool updateShouldNotify(_AppearanceModel old) =>
      controller != old.controller ||
      generation != old.generation ||
      settings != old.settings;

  @override
  bool updateShouldNotifyDependent(
    _AppearanceModel old,
    Set<AppearanceAspect> dependencies,
  ) =>
      controller != old.controller ||
      dependencies.any((a) => _aspectChanged(a, old.settings, settings));
}
