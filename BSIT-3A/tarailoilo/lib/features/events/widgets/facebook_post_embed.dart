import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Shows the original Facebook post (with its photo) using Facebook's
/// official "Embedded Posts" plugin, so the post is displayed from Facebook
/// itself instead of copying its image into the app (Meta's terms).
///
/// Needs internet. On the web build (no WebView) it shows a link instead.
class FacebookPostEmbed extends StatefulWidget {
  const FacebookPostEmbed({super.key, required this.postUrl});

  final String postUrl;

  /// True for links Facebook can embed (public page posts).
  static bool supports(String? url) => url != null && url.contains('facebook.com');

  @override
  State<FacebookPostEmbed> createState() => _FacebookPostEmbedState();
}

class _FacebookPostEmbedState extends State<FacebookPostEmbed> {
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted) // the plugin needs JavaScript
      ..loadRequest(Uri.https('www.facebook.com', '/plugins/post.php', {
        'href': widget.postUrl,
        'show_text': 'true',
        'width': '500',
      }));
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return OutlinedButton.icon(
        onPressed: () => launchUrl(Uri.parse(widget.postUrl), mode: LaunchMode.externalApplication),
        icon: const Icon(Icons.open_in_new),
        label: const Text('View the post on Facebook'),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      // shortcut: fixed height; long posts scroll inside the frame.
      child: SizedBox(height: 560, child: WebViewWidget(controller: controller)),
    );
  }
}
