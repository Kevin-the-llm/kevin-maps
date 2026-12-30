import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/place_links.dart';

/// What a person can do with the place: save it, call it, open its website or share it.
class PlaceButtons extends StatelessWidget {
  const PlaceButtons({super.key, required this.place, required this.onSave});

  final FoundPlace place;
  final VoidCallback onSave;

  Future<void> _open(BuildContext context, Uri link) async {
    final messenger = ScaffoldMessenger.of(context);
    var hasOpened = false;
    try {
      hasOpened = await launchUrl(link, mode: LaunchMode.externalApplication);
    } on Exception {
      // A phone without an app for the link can also answer with an error.
    }
    if (!hasOpened) {
      messenger.showSnackBar(const SnackBar(content: Text('No app here can open that.')));
    }
  }

  Future<void> _share(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(ShareParams(text: shareText(place)));
    } on Exception {
      messenger.showSnackBar(const SnackBar(content: Text("Sharing doesn't work here.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = phoneLink(place);
    final website = websiteLink(place);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _button(Icons.star_outline, 'Save', onSave),
        if (phone != null) _button(Icons.call_outlined, 'Call', () => _open(context, phone)),
        if (website != null) _button(Icons.public, 'Website', () => _open(context, website)),
        _button(Icons.share_outlined, 'Share', () => _share(context)),
      ],
    );
  }

  Widget _button(IconData icon, String words, VoidCallback onPressed) {
    return OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(words));
  }
}
