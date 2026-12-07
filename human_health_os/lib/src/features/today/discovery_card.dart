import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/appearance_scope.dart';
import '../../domain/settings/appearance.dart';
import '../../l10n/strings.dart';
import '../../presentation/widgets/whole_words.dart';
import '../guide/glossary_screen.dart';
import '../help/how_to_screen.dart';
import '../settings/settings_screen.dart';

/// A calm, optional milestone for exploring the app, unrelated to health
/// results or the number of measurements a person enters.
class DiscoveryCard extends StatelessWidget {
  const DiscoveryCard({super.key, this.services});

  /// Lets Settings opened from here reach About Human OS (U032).
  final AppServices? services;

  @override
  Widget build(BuildContext context) {
    final controller = AppearanceScope.read(context);
    final a =
        AppearanceScope.watch(context, AppearanceAspect.discovery) ??
        const AppearanceSettings();
    final s = S.of(context);
    return Card(
      key: const ValueKey('discovery-card'),
      // Not one semantics node around its rows (Q017 review): at 2× text
      // the card is taller than the view, and its rows, dropped from the
      // semantics tree while the card was partly scrolled in, were never
      // added back once in view (a stale clip: "Ayarları aç" 17–27 px in
      // the screen matrix, no node at all in the widget tree). Each row is
      // a node of the page's list, as the tool rows above it are.
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                s.discoveryTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.discoveryCount(a.discovered.length),
              key: const ValueKey('discovery-count'),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: a.discovered.length / DiscoveryStep.values.length,
              semanticsLabel:
                  '${s.discoveryTitle}: ${s.discoveryCount(a.discovered.length)}',
            ),
            const SizedBox(height: 8),
            Text(s.discoveryNote),
            for (final step in DiscoveryStep.values)
              ListTile(
                key: ValueKey('discovery-${step.name}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  a.discovered.contains(step)
                      ? Icons.check_circle_outline
                      : Icons.circle_outlined,
                ),
                // Q014: the icons beside it grow with the text (U050), so
                // at 2× the title's line is narrow; its words stay whole
                // (U042), as in Settings' tiles.
                title: WholeWordText(s.discoveryStep(step)),
                subtitle: a.discovered.contains(step)
                    ? WholeWordText(s.discoveryVisited)
                    : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  if (step != DiscoveryStep.glossary) controller?.visit(step);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => switch (step) {
                        DiscoveryStep.settings => SettingsScreen(
                          services: services,
                        ),
                        DiscoveryStep.glossary => const GlossaryScreen(),
                        DiscoveryStep.howTo => const HowToScreen(),
                      },
                    ),
                  );
                },
              ),
            TextButton(
              key: const ValueKey('discovery-hide'),
              // From the current settings, not this card's snapshot, so a
              // change made elsewhere is never undone.
              onPressed: () => controller?.update(
                controller.value.copyWith(discoveryEnabled: false),
              ),
              child: WholeWordText(s.discoveryHide),
            ),
          ],
        ),
      ),
    );
  }
}
