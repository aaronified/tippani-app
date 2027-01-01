import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../harness/version.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';

/// What one package's licences say, gathered from the framework's registry.
class PackageLicences {
  PackageLicences(this.name);

  final String name;
  final texts = <String>[];
}

/// Every licence the build registered, a package at a time in the order of their names.
Future<List<PackageLicences>> readLicences() async {
  final by = <String, PackageLicences>{};
  await for (final entry in LicenseRegistry.licenses) {
    final text = entry.paragraphs.map((p) => p.text).join('\n\n');
    for (final package in entry.packages) {
      by.putIfAbsent(package, () => PackageLicences(package)).texts.add(text);
    }
  }
  return by.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// About and licences: what the app is, under which licence, and the licence of everything built into it. The
/// framework's own page for this wears none of the app's bar, paper or type, and names itself in American spelling
/// under a row that does not (ADR-0166), so the app lists the same registry on a page of its own.
class LicencesScreen extends StatefulWidget {
  const LicencesScreen({super.key, this.read = readLicences});

  /// Where the licences come from; a test gives its own.
  final Future<List<PackageLicences>> Function() read;

  @override
  State<LicencesScreen> createState() => _LicencesScreenState();
}

class _LicencesScreenState extends State<LicencesScreen> {
  late final Future<List<PackageLicences>> _licences = widget.read();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(title: Text(context.tr('app.hub.about'))),
      body: UnderTheBar(
        builder: (context) => FutureBuilder<List<PackageLicences>>(
          future: _licences,
          builder: (context, snap) => ListView(
            padding: PageHead.under(context),
            children: [
              SurfaceCard(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        context.tr(
                          'app.settings.tippani_for_android_app_version',
                          {'app_version': appVersion},
                        ),
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        context.tr('app.settings.free_software_gpl_3_0_source'),
                      ),
                      Text(context.tr('app.settings.icons_by_tabler')),
                    ],
                  ),
                ),
              ),
              if (!snap.hasData && !snap.hasError)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              for (final p in snap.data ?? const <PackageLicences>[])
                SurfaceCard(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _Package(p, muted: muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One package: a card that opens on its licences' words.
class _Package extends StatefulWidget {
  const _Package(this.package, {required this.muted});

  final PackageLicences package;
  final Color muted;

  @override
  State<_Package> createState() => _PackageState();
}

class _PackageState extends State<_Package> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = widget.package;
    return ExpansionTile(
      // the card is the divider: no lines of its own, and no accent colour for being open
      shape: const Border(),
      collapsedShape: const Border(),
      textColor: theme.colorScheme.onSurface,
      iconColor: widget.muted,
      collapsedIconColor: widget.muted,
      trailing: Icon(_open ? Ti.chevronUp : Ti.chevronDown),
      onExpansionChanged: (open) => setState(() => _open = open),
      title: Text(p.name),
      subtitle: Text(trn('app.licences.count', p.texts.length)),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, text) in p.texts.indexed) ...[
          if (i > 0) const Divider(height: 24),
          Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: widget.muted),
          ),
        ],
      ],
    );
  }
}
