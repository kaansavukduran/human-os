import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/capabilities.dart';
import '../../domain/records/health_record.dart';
import '../../l10n/strings.dart';
import '../../presentation/theme/spacing.dart';
import '../../presentation/widgets/status_chip.dart';
import '../../presentation/widgets/text_icon.dart';
import '../../presentation/widgets/whole_words.dart';

/// Settings → About Human OS (U032): the facts about this build (version,
/// source revision, Flutter and Dart, record schema, build profile and
/// platform) and what works on this device. They used to close Today; a
/// person with no prior knowledge does not need them there, support does.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      // Drawn smaller rather than ellipsized when the top bar is too narrow
      // for the title at the person's text size (Q003, matching U035).
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(s.aboutTitle),
        ),
      ),
      body: ReadingWidth.builder(
        builder: (context) => ListView(
          key: const ValueKey('screen-about'),
          padding: readingPadding(context, const EdgeInsets.all(16)),
          children: [
            _Section(
              key: const ValueKey('about-build'),
              title: s.thisBuild,
              child: Column(
                children: [
                  _KeyValue(s.profile, s.profileName(services.config.profile)),
                  _KeyValue(s.version, s.buildFact(services.config.version)),
                  _KeyValue(s.platform, services.registry.platform.name),
                  _KeyValue(
                    s.sourceRevision,
                    s.buildFact(services.config.shortRevision),
                  ),
                  _KeyValue(
                    s.flutterVersion,
                    s.buildFact(services.config.flutterVersion),
                  ),
                  _KeyValue(
                    s.dartVersion,
                    s.buildFact(services.config.dartVersion),
                  ),
                  _KeyValue(
                    s.recordSchema,
                    'v${HealthRecord.currentSchemaVersion}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              key: const ValueKey('about-capabilities'),
              title: s.capabilities,
              child: Column(
                children: [
                  for (final c in services.registry.capabilities)
                    Padding(
                      key: ValueKey('about-cap-${c.id}'),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: _CapabilityRow(
                        title: s.capText(c.label),
                        detail: s.capText(c.detail),
                        label: switch (c.status) {
                          CapabilityStatus.available => s.available,
                          CapabilityStatus.notImplemented => s.notImplemented,
                          CapabilityStatus.notRequired => s.notRequired,
                          CapabilityStatus.off => s.savingOff,
                          CapabilityStatus.unsupportedOnPlatform =>
                            s.unsupported,
                        },
                        tone: switch (c.status) {
                          CapabilityStatus.available => StatusTone.ok,
                          CapabilityStatus.notImplemented => StatusTone.muted,
                          CapabilityStatus.notRequired => StatusTone.ok,
                          CapabilityStatus.off => StatusTone.info,
                          CapabilityStatus.unsupportedOnPlatform =>
                            StatusTone.info,
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      // Keep child semantics separate so headings are not merged with body text.
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              header: true,
              child: WholeWordText(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.k, this.v);

  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      // Both sides may wrap: a long value (e.g. DEVELOPMENT at 2x text on a
      // 320 dp phone) overflowed a fixed-width value cell.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Never broken inside a word: a word wider than its half is drawn
          // just small enough to stay whole ("GELİŞTİRME" at 2× text on a
          // 320 dp phone broke as "GELİŞTİR / ME"; U046).
          Expanded(child: WholeWordText(k, style: text.bodyMedium)),
          const SizedBox(width: 8),
          Flexible(
            child: WholeWordText(
              v,
              textAlign: TextAlign.end,
              style: text.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A capability: its name and what it means here, with its status chip
/// beside them when both fit, else under them (Q014: at 2× text on a
/// 320 dp phone the chip beside them left a half-width column, and the
/// name, the detail and the chip's own label broke inside words,
/// "Anahtar koruma / sı", "Kullanı / labilir"). Words stay whole (U042).
class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow({
    required this.title,
    required this.detail,
    required this.label,
    required this.tone,
  });

  final String title;
  final String detail;
  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double width(String t, TextStyle? style) {
      final p = TextPainter(
        text: TextSpan(text: t, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    double widestWord(String t, TextStyle? style) => [
      0.0,
      for (final w in t.split(RegExp(r'\s+'))) width(w, style),
    ].reduce(math.max);

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WholeWordText(title, style: text.titleMedium),
        WholeWordText(detail, style: text.bodyMedium),
      ],
    );
    final chip = StatusChip(label: label, tone: tone);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The chip on one line (its label, icon, gap, padding and border).
        final chipWidth =
            width(
              label,
              text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
            ) +
            StatusChip.iconSize * iconGrowth(scaler) +
            4 +
            2 * 8 +
            2 * 1;
        final longest = math.max(
          widestWord(title, text.titleMedium),
          widestWord(detail, text.bodyMedium),
        );
        if (chipWidth + 8 + longest <= constraints.maxWidth) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: words),
              const SizedBox(width: 8),
              chip,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [words, const SizedBox(height: 4), chip],
        );
      },
    );
  }
}
