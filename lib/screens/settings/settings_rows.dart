import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import '../prefs_widgets.dart';

/// Which row of a page was asked for: by a tile on the Settings screen or a search result. [Marked] reads it.
class SettingsFocus extends InheritedWidget {
  const SettingsFocus({super.key, required this.id, required super.child});

  final String? id;

  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsFocus>()?.id;

  @override
  bool updateShouldNotify(SettingsFocus old) => old.id != id;
}

/// One page under Settings: the groups, and where [focus] names a row, that row brought into view as the page opens.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.focus,
    this.buildAll = false,
  });

  final String title;
  final List<Widget> children;
  final String? focus;

  /// Every group built at once, for a page that opens somewhere down itself.
  final bool buildAll;

  @override
  Widget build(BuildContext context) => SettingsFocus(
    id: focus,
    child: PrefPage(
      title: title,
      buildAll: buildAll || focus != null,
      children: children,
    ),
  );
}

/// A row that can be asked for by name. When it is, it is scrolled to and lit for a moment, so the eye finds it; at rest
/// it is the row and nothing else.
class Marked extends StatefulWidget {
  const Marked(this.id, {super.key, required this.child});

  final String id;
  final Widget child;

  @override
  State<Marked> createState() => _MarkedState();
}

class _MarkedState extends State<Marked> with SingleTickerProviderStateMixin {
  AnimationController? _light;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_light != null || SettingsFocus.of(context) != widget.id) return;
    final still = MediaQuery.disableAnimationsOf(context);
    _light = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
      value: still ? 1 : 0,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // a little down from the top, clear of the bar over the page
      Scrollable.ensureVisible(context, alignment: 0.3);
      if (!still) _light!.forward();
    });
  }

  @override
  void dispose() {
    _light?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = _light;
    if (light == null) return widget.child;
    final colour = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: light,
              // held, then faded away
              builder: (context, _) => ColoredBox(
                key: const ValueKey('settings-mark'),
                color: colour.withValues(
                  alpha: 0.18 * (1 - Curves.easeInQuart.transform(light.value)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A row that opens a page or does something, on a card of settings. [whyNot] greys it and says why, in words that can
/// still be read (ADR-0138).
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    required this.onTap,
    this.whyNot,
    this.trailing,
    this.count = 0,
    this.countLabel,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;

  /// In place of [subtitle], where the line is more than words.
  final Widget? subtitleWidget;
  final VoidCallback? onTap;
  final String? whyNot;

  /// In place of the chevron.
  final Widget? trailing;

  /// What waits behind the row, as a badge beside the chevron; 0 draws none.
  final int count;
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    final off = whyNot != null;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListTile(
      enabled: !off,
      leading: icon == null ? null : Icon(icon),
      title: Text(title),
      subtitle: off
          ? Text(whyNot!, style: TextStyle(color: muted))
          : subtitleWidget ?? (subtitle == null ? null : Text(subtitle!)),
      trailing: off
          ? null
          : count > 0
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(label: Text(countLabel ?? '$count')),
                const SizedBox(width: 8),
                const Icon(Ti.chevronRight),
              ],
            )
          : trailing ?? const Icon(Ti.chevronRight),
      onTap: off ? null : onTap,
    );
  }
}

/// A line that only says something, on a card of settings.
class SettingsNote extends StatelessWidget {
  const SettingsNote(this.text, {super.key, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: icon == null ? null : Icon(icon),
    title: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// A card of rows with no heading, on the same edges as a [PrefGroup].
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: SurfaceCard(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      clipBehavior: Clip.antiAlias,
      child: CardRows(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// What an unpaired phone is missing, said where it would be, with the button that pairs it.
class PairingNote extends StatelessWidget {
  const PairingNote({super.key, required this.onPair});

  final VoidCallback onPair;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(prefInset + 8, 8, prefInset, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(
          context.tr('app.settings.sync_needs_pairing'),
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        FilledButton.icon(
          onPressed: onPair,
          icon: const Icon(Ti.deviceMobileCode),
          label: Text(context.tr('app.home.pair_this_phone')),
        ),
      ],
    ),
  );
}
