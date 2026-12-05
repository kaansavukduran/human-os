import 'dart:async' show Completer, unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/redact.dart' show logEvent;
import '../domain/ports/health_repository.dart' show StorageDurability;
import '../domain/settings/appearance.dart';
import '../domain/settings/date_style.dart';
import '../features/onboarding/first_run_screen.dart';
import '../data/local/encrypted_vault.dart';
import '../data/local/log_repository.dart' show storageCloseWait;
import '../data/local/sealed_preferences.dart' show SealedAppearanceStore;
import '../features/vault/vault_gate_screen.dart';
import '../l10n/strings.dart';
import '../navigation/app_shell.dart';
import '../presentation/theme/human_os_theme.dart';
import '../presentation/widgets/interface_scale.dart';
import '../presentation/widgets/text_icon.dart' show iconGrowth;
import 'app_lock.dart';
import 'save_status.dart';
import 'app_services.dart';
import 'appearance_scope.dart';
import 'bootstrap.dart';

/// The app. Builds that keep an encrypted vault start at the vault gate
/// ([gate]); the shell appears once the gate hands over [AppServices].
class HumanOsApp extends StatefulWidget {
  const HumanOsApp({
    super.key,
    this.services,
    this.gate,
    this.appearance,
    this.offerFirstRun = false,
    this.offerIntroBeforeNewVault = false,
  }) : assert(services != null || gate != null);

  factory HumanOsApp.start(
    AppStartup startup, {
    AppearanceController? appearance,
    bool offerFirstRun = false,
    bool offerIntroBeforeNewVault = false,
  }) => HumanOsApp(
    services: startup.services,
    gate: startup.gate,
    appearance: appearance,
    offerFirstRun: offerFirstRun && appearance != null,
    offerIntroBeforeNewVault: offerIntroBeforeNewVault,
  );

  final AppServices? services;
  final VaultGate? gate;

  /// Language, theme, accent and text size; a session-only default when
  /// null (tests).
  final AppearanceController? appearance;

  /// Shows the short introduction once (the real app; tests opt in).
  final bool offerFirstRun;

  /// Shows the introduction before the passphrase screen when no vault
  /// exists yet (a first start of an encrypted build; G-64). The choices
  /// apply for this session; nothing is written before the vault exists,
  /// and a later start finds the vault and skips the introduction.
  final bool offerIntroBeforeNewVault;

  @override
  State<HumanOsApp> createState() => _HumanOsAppState();
}

class _HumanOsAppState extends State<HumanOsApp> {
  void _vaultOpened(AppServices s) {
    setState(() {
      _use(s);
      _lockedNotice = false;
    });
    final prefs = s.vaultPreferences;
    final current = _appearance.store;
    // Only a session store is replaced: a store that already keeps choices
    // (development desktop) stays as it is. A sealed store still attached
    // belongs to a vault the app lock closed (its detach failed): it is
    // replaced too, or later changes would go to the closed vault (U048,
    // P001 review P-8b).
    if (prefs != null &&
        !identical(current, prefs) &&
        (!current.persistent || current is SealedAppearanceStore)) {
      _appearance.adopt(prefs);
    } else if (prefs == null && current is SealedAppearanceStore) {
      // A session without a vault store ("Continue without saving") keeps
      // its choices in memory only: never the closed vault's store, whose
      // saves would all fail, and never a plaintext file (U049, U048
      // review U-5).
      _appearance.store = MemoryAppearanceStore(_appearance.value);
    }
  }

  void _finishIntro() {
    setState(() => _introDone = true);
    _appearance.update(_appearance.value.copyWith(firstRunDone: true));
  }

  AppServices? _services;

  /// Shows [s] and follows it when a session-only restore replaces it
  /// (G-29, G-32).
  void _use(AppServices? s) {
    _services?.replacedBy?.removeListener(_replaced);
    _services = s;
    s?.replacedBy?.addListener(_replaced);
  }

  void _replaced() {
    final next = _services?.replacedBy?.value;
    if (next != null && mounted) setState(() => _use(next));
  }

  bool _introDone = false;

  /// The gate shown while no services are open: the one the app started
  /// with, or a new one after the app lock (G-36).
  VaultGate? _gate;

  /// The gate is shown because the app locked itself.
  bool _lockedNotice = false;
  bool _locking = false;

  /// Replaced on each app lock, so the gate starts a new navigator stack.
  var _navigator = GlobalKey<NavigatorState>();

  /// Snack bars are cleared on lock: an action on one ("Show on Timeline")
  /// must not act on a closed shell. Replaced on each app lock with the
  /// navigator, so a snack bar goes with the closed shell even when
  /// clearing it failed (U049, U048 review U-3).
  var _messenger = GlobalKey<ScaffoldMessengerState>();

  /// The app lock (G-36, D-046): open sheets and pages close (unsaved
  /// typing is discarded), the gate comes back at once, then the vault is
  /// closed: a record write in flight finishes, the decrypted state and
  /// the key are dropped. Nothing is written.
  Future<void> _lock(AppLockCause cause) async {
    final s = _services;
    final gate = _gate;
    final close = s?.closeVault;
    if (_locking || s == null || gate == null || close == null) return;
    _locking = true;
    // The gate shows at once; an Unlock pressed before the close below has
    // given the lock up waits for it (U047, S002 R-4), instead of meeting
    // this process's own lock as "Open in another window".
    final closed = Completer<void>();
    try {
      // Each UI step stands alone: one that throws skips neither the next
      // one nor the close below (P001, U047 review R-3).
      _lockStep('pages', () {
        _navigator.currentState?.popUntil((r) => r.isFirst);
      });
      _lockStep('snack_bars', () {
        _messenger.currentState?.clearSnackBars();
      });
      // Preferences were sealed with this vault's key: later changes stay
      // for this session until the next unlock adopts the vault's store.
      _lockStep('preferences', _appearance.detachStore);
      _lockStep('gate', () {
        setState(() {
          _use(null);
          // A new navigator: every page and sheet of the closed shell goes
          // with the old one, even when closing them above failed, so
          // nothing stays above the gate (U048, P001 review P-8a).
          _navigator = GlobalKey<NavigatorState>();
          _messenger = GlobalKey<ScaffoldMessengerState>();
          _gate = gate.withInspection(
            const VaultInspection(VaultAccess.unlock),
            pendingClose: closed.future,
          );
          _lockedNotice = true;
        });
      });
      // Bounded (S003): a preferences save that hangs never keeps the
      // vault open.
      await _appearance.pendingSaves.timeout(
        storageCloseWait,
        onTimeout: () {},
      );
    } catch (e) {
      logEvent('app_lock_failed', error: e);
    } finally {
      // Whatever happened above, the vault is closed: the key is dropped
      // and the single-instance lock given up.
      try {
        await close();
        logEvent('app_locked', fields: {'cause': cause.name});
      } catch (e) {
        logEvent('app_lock_failed', error: e);
      } finally {
        _locking = false;
        closed.complete();
      }
    }
  }

  /// One UI step of the app lock; an error is logged, never rethrown.
  void _lockStep(String step, void Function() run) {
    try {
      assert(() {
        debugAppLockStepFault?.call(step);
        return true;
      }());
      run();
    } catch (e) {
      logEvent('app_lock_step_failed', error: e, fields: {'step': step});
    }
  }

  AppLockAvailability get _lockAvailability {
    final s = _services;
    if (s == null) return AppLockAvailability.nothingSaved;
    if (s.closeVault != null) return AppLockAvailability.available;
    return s.storage.durability == StorageDurability.memoryOnly
        ? AppLockAvailability.nothingSaved
        : AppLockAvailability.unencrypted;
  }

  late AppearanceController _appearance =
      widget.appearance ?? AppearanceController(MemoryAppearanceStore());

  @override
  void initState() {
    super.initState();
    _gate = widget.gate;
    _use(widget.services);
    _appearance.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _appearance.removeListener(_changed);
    // The app goes away (S002): an open vault is closed, so its key is
    // dropped and its single-instance lock given up for another window.
    // The process ending drops the lock as well.
    final close = _services?.closeVault;
    if (close != null) {
      unawaited(
        close().catchError(
          (Object e) => logEvent('app_close_failed', error: e),
        ),
      );
    }
    _use(null);
    super.dispose();
  }

  @override
  void didUpdateWidget(HumanOsApp old) {
    super.didUpdateWidget(old);
    // A new app instance (a test's "relaunch") starts from its own inputs.
    if (widget.services != old.services || widget.gate != old.gate) {
      _use(widget.services);
      _gate = widget.gate;
      _lockedNotice = false;
    }
    if (widget.appearance != null && widget.appearance != _appearance) {
      _appearance.removeListener(_changed);
      _appearance = widget.appearance!..addListener(_changed);
    }
  }

  /// The light and dark themes, rebuilt only when an input to them changes:
  /// an unrelated rebuild returns the identical instances.
  Object? _themeKey;
  late (ThemeData, ThemeData) _themes;

  (ThemeData, ThemeData) _themesFor(AppearanceSettings a, double growth) {
    final key = (
      a.palette,
      a.accent,
      a.highContrast,
      a.density,
      a.font,
      a.wideSpacing,
      a.reduceMotion,
      growth,
    );
    if (key == _themeKey) return _themes;
    ThemeData build(Brightness b) => buildHumanOsTheme(
      b,
      accentChoice: a.accent,
      palette: a.palette,
      highContrast: a.highContrast,
      compact: a.density == Density.compact,
      fontFamily: fontFamilyFor(a.font),
      wideSpacing: a.wideSpacing,
      reduceMotion: a.reduceMotion,
      iconGrowth: growth,
    );
    // A named palette has one look; both slots share it.
    final light = build(Brightness.light);
    _themes = (
      light,
      paletteBrightness(a.palette) == null ? build(Brightness.dark) : light,
    );
    _themeKey = key;
    return _themes;
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    final a = _appearance.value;
    // Every displayed time follows the chosen style (display only).
    displayDateOrder = a.dateOrder;
    displayClock = a.clock;
    // Icons beside text grow with the person's text size (the system's
    // times the chosen size), within limits (U050); rounded, so a tiny
    // change does not rebuild the themes.
    final growth =
        (iconGrowth(_Scaled(MediaQuery.textScalerOf(context), a.textFactor)) *
                100)
            .round() /
        100;
    final themes = _themesFor(a, growth);
    final lockable = _lockAvailability == AppLockAvailability.available;
    return AppearanceScope(
      controller: _appearance,
      child: MaterialApp(
        navigatorKey: _navigator,
        title: 'Human OS',
        debugShowCheckedModeBanner: false,
        theme: themes.$1,
        darkTheme: themes.$2,
        // A named palette has its own brightness (U031); the saved theme
        // stays for Standard.
        themeMode: switch (paletteBrightness(a.palette)) {
          Brightness.dark => ThemeMode.dark,
          Brightness.light => ThemeMode.light,
          null => switch (a.theme) {
            ThemeChoice.system => ThemeMode.system,
            ThemeChoice.light => ThemeMode.light,
            ThemeChoice.dark => ThemeMode.dark,
          },
        },
        locale: switch (a.language) {
          LanguageChoice.system => null,
          LanguageChoice.tr => const Locale('tr'),
          LanguageChoice.en => const Locale('en'),
        },
        supportedLocales: const [Locale('en'), Locale('tr')],
        localeListResolutionCallback: (locales, supported) {
          for (final locale in locales ?? const <Locale>[]) {
            if (locale.languageCode == 'tr' || locale.languageCode == 'en') {
              return Locale(locale.languageCode);
            }
          }
          return const Locale('tr');
        },
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // The chosen text size multiplies what the system asks for.
        builder: (context, child) {
          // 12-hour markers of the displayed language (U028).
          displayDayPeriods = S(langOf(context)).dayPeriods;
          final mq = MediaQuery.of(context);
          final factor = a.textFactor;
          return MediaQuery(
            data: mq.copyWith(textScaler: _Scaled(mq.textScaler, factor)),
            child: AppLockScope(
              availability: _lockAvailability,
              child: InterfaceScale(
                percent: a.interfacePercent,
                child: AppLockGuard(
                  idle: lockable && a.lockAfterMinutes > 0
                      ? Duration(minutes: a.lockAfterMinutes)
                      : null,
                  lockWhenHidden: lockable && a.lockWhenHidden,
                  onLock: _lock,
                  // The app's snack bars live here, below the lock guard
                  // and above the navigator: a new key on each lock drops
                  // them without restarting the guard's timers (U049). The
                  // unkeyed parent lets the old messenger (and the old
                  // navigator in it) go before the new one is built; as a
                  // direct child of the guard's Stack, the new navigator
                  // would be built first and lose its HeroController.
                  // A save that waits for the disk is said above every
                  // page (S003).
                  child: SaveStatusArea(
                    watch: services?.writeWatch,
                    child: KeyedSubtree(
                      child: ScaffoldMessenger(key: _messenger, child: child!),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        home: services != null
            ? (widget.offerFirstRun && !a.firstRunDone && !_introDone
                  ? FirstRunScreen(onDone: _finishIntro)
                  : AppShell(key: ObjectKey(services), services: services))
            // Only with a store that keeps nothing: choices made here must
            // not reach the disk before the vault exists.
            : (widget.offerIntroBeforeNewVault &&
                      !_appearance.store.persistent &&
                      !_introDone &&
                      !a.firstRunDone &&
                      _gate!.inspection.access == VaultAccess.create
                  ? FirstRunScreen(onDone: _finishIntro)
                  : VaultGateScreen(
                      key: ObjectKey(_gate),
                      gate: _gate!,
                      onReady: _vaultOpened,
                      lockedNotice: _lockedNotice,
                    )),
      ),
    );
  }
}

/// Tests only: called with each app lock step's name before it runs, in
/// debug builds; a throw stands for that step failing (U049).
@visibleForTesting
void Function(String step)? debugAppLockStepFault;

/// The bundled family for a font choice; null keeps the device font.
String? fontFamilyFor(FontChoice f) => switch (f) {
  FontChoice.system => null,
  FontChoice.legible => 'AtkinsonHyperlegibleNext',
  FontChoice.dyslexic => 'OpenDyslexic',
  FontChoice.lexend => 'Lexend',
};

class _Scaled extends TextScaler {
  const _Scaled(this.base, this.factor);

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is _Scaled && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}
