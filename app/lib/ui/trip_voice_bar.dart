import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/sentence_recorder.dart';
import '../data/trip_voice.dart';

/// Listens to one sentence of the driver as soon as it shows, and tells what
/// they asked for.
class TripVoiceBar extends StatefulWidget {
  const TripVoiceBar({
    super.key,
    required this.voice,
    required this.onRecorded,
    required this.onRequest,
    required this.onClose,
  });

  final TripVoice voice;

  /// Told when the microphone is off again, also after this bar is gone.
  final VoidCallback onRecorded;
  final ValueChanged<SpokenRequest> onRequest;
  final VoidCallback onClose;

  @override
  State<TripVoiceBar> createState() => _TripVoiceBarState();
}

class _TripVoiceBarState extends State<TripVoiceBar> {
  bool _isListening = true;

  @override
  void initState() {
    super.initState();
    unawaited(_listen());
  }

  @override
  void dispose() {
    unawaited(widget.voice.recorder.stop());
    super.dispose();
  }

  Future<void> _listen() async {
    final onRecorded = widget.onRecorded;
    Uint8List? sound;
    var problem = "I didn't hear anything.";
    try {
      sound = await widget.voice.recorder.record();
    } on NoMicrophone {
      problem = "I can't use the microphone.";
    } finally {
      onRecorded();
    }
    if (!mounted) return;
    if (sound == null) return widget.onRequest(SpokenRequest.problem(problem));
    setState(() => _isListening = false);
    final request = await widget.voice.understand(sound);
    if (mounted) widget.onRequest(request);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        spacing: 12,
        children: [
          const Icon(Icons.mic, size: 32),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isListening ? "I'm listening." : 'One moment.',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                if (_isListening)
                  const Text('Say “find gas”, “mute” or “stop”.', style: TextStyle(fontSize: 17)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close the microphone',
            iconSize: 30,
            onPressed: widget.onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}
