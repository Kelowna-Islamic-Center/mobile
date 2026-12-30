import "package:flutter/material.dart";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:kelowna_islamic_center/services/athan_alarm_service.dart";

// Settings row for choosing the sound of an alert: a built-in sound, the user's own file, or picking a new file.
class AlertSoundTile extends StatelessWidget {
  static const String _chooseFileAction = "choose_file_action";

  final CustomAudioSlot slot;
  final Widget icon;
  final String title;
  final String? description;
  final bool enabled;
  // Audio setting values and their labels. The first one is shown when the stored value isn't available.
  final Map<String, String> builtInSounds;
  final String? selectedSound;
  final String customFilePath;
  final String customFileName;
  final bool allowCustomFile;
  // The alert a file is currently being picked for, if any. Only one file can be picked at a time.
  final CustomAudioSlot? pickingSlot;
  final ValueChanged<String> onSoundSelected;
  final VoidCallback onChooseFile;
  // Shows a button to play the sound, if set
  final VoidCallback? onPreview;

  const AlertSoundTile({
    super.key,
    required this.slot,
    required this.icon,
    required this.title,
    this.description,
    required this.enabled,
    required this.builtInSounds,
    required this.selectedSound,
    required this.customFilePath,
    required this.customFileName,
    required this.allowCustomFile,
    required this.pickingSlot,
    required this.onSoundSelected,
    required this.onChooseFile,
    this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    AppLocalizations l10n = AppLocalizations.of(context)!;
    Map<String, String> sounds = {
      ...builtInSounds,
      if (allowCustomFile && customFilePath.isNotEmpty)
        AthanAlarmService.customAudio: customFileName.isEmpty ? l10n.customSound : customFileName,
    };

    return ListTile(
      enabled: enabled,
      leading: icon,
      title: Text(title),
      trailing: onPreview == null
          ? null
          : IconButton(
              tooltip: l10n.athanNotificationPreviewTitle,
              onPressed: enabled ? onPreview : null,
              icon: const Icon(Icons.play_circle_fill_rounded)),
      // The dropdown is below the title instead of trailing, so long file names get the full width
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (description != null) Text(description!),
          DropdownButton<String>(
            isExpanded: true,
            value: sounds.containsKey(selectedSound) ? selectedSound : sounds.keys.first,
            items: [
              for (MapEntry<String, String> sound in sounds.entries)
                DropdownMenuItem<String>(
                  value: sound.key,
                  child: Text(sound.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              if (allowCustomFile)
                DropdownMenuItem<String>(
                  value: _chooseFileAction,
                  child: Row(children: [
                    const Icon(Icons.folder_open_rounded),
                    const SizedBox(width: 10),
                    Flexible(child: Text(l10n.chooseSoundFile, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
            ],
            onChanged: (enabled && pickingSlot == null)
                ? (value) {
                    if (value == _chooseFileAction) {
                      onChooseFile();
                    } else if (value != null) {
                      onSoundSelected(value);
                    }
                  }
                : null,
          ),
          if (pickingSlot == slot) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            const SizedBox(height: 4),
            Text(l10n.addingSoundFile),
          ],
        ],
      ),
    );
  }
}
