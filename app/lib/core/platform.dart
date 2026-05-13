import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// True when the app is running on iOS or Android. Returns false on web,
/// macOS, Windows, Linux — anywhere a `tel:` URI can't reach a dialer.
bool get isMobilePlatform {
  if (kIsWeb) return false;
  return Platform.isAndroid || Platform.isIOS;
}

/// Opens the system dialer with the given phone number pre-filled. The user
/// still has to tap the green button — we never auto-dial. Returns true on
/// success; on failure (no dialer / cancelled) shows a snackbar.
///
/// The number is normalised to digits and a single leading `+` so spaces,
/// dashes and brackets in stored data don't break the `tel:` URI.
Future<bool> dialPhone(BuildContext context, String rawNumber) async {
  final normalised = _normalisePhone(rawNumber);
  if (normalised.isEmpty) return false;
  final uri = Uri(scheme: 'tel', path: normalised);
  try {
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Couldn't open dialer for $rawNumber")),
      );
    }
    return ok;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Call failed: $e')),
      );
    }
    return false;
  }
}

String _normalisePhone(String raw) {
  final buf = StringBuffer();
  var sawPlus = false;
  for (final ch in raw.trim().runes) {
    final c = String.fromCharCode(ch);
    if (c == '+' && !sawPlus && buf.isEmpty) {
      buf.write('+');
      sawPlus = true;
    } else if (RegExp(r'[0-9]').hasMatch(c)) {
      buf.write(c);
    }
  }
  return buf.toString();
}
