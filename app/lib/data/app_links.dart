import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The links that other apps open in this one. Tests give their own.
abstract interface class AppLinks {
  /// Calls [open] with each link, also with one that already waits.
  void listen(void Function(String link) open);

  void stopListening();
}

/// Returns the phone's links, or null on the website.
AppLinks? phoneLinks() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return const PhoneLinks();
}

/// LinkChannel.kt is the other side.
class PhoneLinks implements AppLinks {
  const PhoneLinks();

  static const _calls = MethodChannel('io.github.kevin_the_llm.kevinmaps/links');

  @override
  void listen(void Function(String link) open) {
    Future<void> openWaiting() async {
      final link = await _calls.invokeMethod<String>('take');
      if (link != null) open(link);
    }

    _calls.setMethodCallHandler((_) => openWaiting());
    // The link that started the app came before anybody listened.
    openWaiting();
  }

  @override
  void stopListening() => _calls.setMethodCallHandler(null);
}
