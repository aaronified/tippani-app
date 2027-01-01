import 'package:flutter/material.dart';

import '../../api/server_standing.dart';
import '../../app_controller.dart';
import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../theme/tabler.dart';
import '../../widgets/toggles.dart';
import '../connect_screen.dart' show serverNeedsWords;
import '../listen/speech_check_screen.dart';
import '../prefs_widgets.dart';
import '../speech_models_admin_screen.dart';
import 'settings_rows.dart';

/// Settings > Listening > Clips into words: what writes down a bookmarked clip, on this phone and on the server.
class ClipsPage extends StatelessWidget {
  const ClipsPage({super.key, required this.kit, this.controller, this.focus});

  final ListenKit kit;

  /// The connection; null takes the one [ListenScope] carries.
  final AppController? controller;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller ?? ListenScope.of(context)?.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([kit.prefs, ?controller]),
      builder: (context, _) => SettingsPage(
        title: context.tr('app.hub.clips'),
        focus: focus,
        children: [
          PrefGroup(
            title: context.tr('app.hub.on_phone'),
            footer: context.tr('app.hub.online_sent'),
            children: [
              Marked(
                'online',
                child: AppSwitchRow(
                  title: Text(context.tr('app.listen.allow_online_speech')),
                  subtitle: Text(context.tr('app.hub.online_note')),
                  value: kit.prefs.allowOnlineSpeech,
                  onChanged: kit.prefs.setAllowOnlineSpeech,
                ),
              ),
              Marked(
                'speech_check',
                child: SettingsRow(
                  icon: Ti.microphone,
                  title: context.tr('app.hub.try_each'),
                  subtitle: context.tr('app.hub.try_note'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SpeechCheckScreen(kit: kit),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (controller != null && controller.paired)
            _server(context, controller),
        ],
      ),
    );
  }

  Widget _server(BuildContext context, AppController controller) {
    final capabilities = controller.check?.capabilities;
    return PrefGroup(
      title: context.tr('app.hub.on_server'),
      children: [
        Marked(
          'server_models',
          child: SettingsRow(
            icon: Ti.cloudDownload,
            title: context.tr('app.hub.server_models'),
            subtitle: context.tr('app.speech_admin.row_subtitle'),
            whyNot: ServerFeature.speechModels.lackedBy(capabilities)
                ? serverNeedsWords(ServerFeature.speechModels, capabilities)
                : null,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SpeechModelsAdminScreen(
                  call: speechModelsCallFor(controller),
                  capabilities: capabilities,
                  admin: controller.isAdmin,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
