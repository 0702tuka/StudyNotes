import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// In-app ChatGPT. The user signs in with their own ChatGPT account;
/// the app never sends anything automatically. A prepared prompt is
/// copied to the clipboard so it can be pasted into the chat.
///
/// webview_flutter has no Windows implementation, so on Windows (and
/// Linux) this screen offers to open ChatGPT in the external browser
/// instead.
class ChatGptScreen extends StatefulWidget {
  const ChatGptScreen({super.key, this.initialPrompt});

  /// Prompt text prepared by the caller (note content, a template…).
  /// Copied to the clipboard on open; never auto-sent.
  final String? initialPrompt;

  static bool get webViewSupported =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  static final Uri chatGptUri = Uri.parse('https://chatgpt.com/');

  @override
  State<ChatGptScreen> createState() => _ChatGptScreenState();
}

/// Open ChatGPT in-app, optionally with a prepared [prompt].
Future<void> openChatGpt(BuildContext context, {String? prompt}) {
  return Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ChatGptScreen(initialPrompt: prompt)),
  );
}

/// Template prompt for turning a print photo into flashcard CSV.
/// The user attaches the photo themselves in ChatGPT, then pastes
/// the CSV result into the flashcard import.
const chatGptCsvPrompt =
    '添付したプリント画像の内容を、暗記カード用のCSVにしてください。'
    '各行は「問題,答え」の形式で、CSVだけを出力してください。'
    '説明文やコードブロックは不要です。'
    '表や単語リストならそのまま行ごとに、用語と意味、英単語と日本語訳、'
    '問題と答えの対応で出力してください。読み取れない部分は推測せず省略してください。';

class _ChatGptScreenState extends State<ChatGptScreen> {
  WebViewController? _controller;
  var _progress = 0;
  String? _prompt;

  @override
  void initState() {
    super.initState();
    _prompt = widget.initialPrompt?.trim();
    if (_prompt != null && _prompt!.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _prompt!));
    }
    if (ChatGptScreen.webViewSupported) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
            onNavigationRequest: (request) {
              final host = Uri.tryParse(request.url)?.host ?? '';
              final allowed =
                  host == 'chatgpt.com' ||
                  host.endsWith('.chatgpt.com') ||
                  host == 'openai.com' ||
                  host.endsWith('.openai.com') ||
                  host == 'auth.openai.com' ||
                  host.endsWith('.auth0.com') ||
                  host == 'accounts.google.com' ||
                  host == 'appleid.apple.com' ||
                  host == 'login.microsoftonline.com';
              if (allowed) return NavigationDecision.navigate;
              final uri = Uri.tryParse(request.url);
              if (uri != null) {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadRequest(ChatGptScreen.chatGptUri);
    }
  }

  Future<void> _copyPrompt(String prompt) async {
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    setState(() => _prompt = prompt);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('質問文をコピーしました。ChatGPTに貼り付けて送信してください')),
    );
  }

  Future<void> _openExternal() async {
    final ok = await launchUrl(
      ChatGptScreen.chatGptUri,
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ブラウザを開けませんでした')));
    }
  }

  Widget _promptBar() {
    return Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.content_paste, size: 18),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                '質問文をコピーしました。ChatGPTの入力欄に貼り付けて、自分で送信してください',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
            TextButton(
              onPressed: () => _copyPrompt(_prompt!),
              child: const Text('もう一度コピー'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackBody() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.chat_bubble_outline, size: 56),
            const SizedBox(height: 16),
            const Text(
              'この端末ではアプリ内表示に対応していないため、'
              'ChatGPTはブラウザで開きます。',
              textAlign: TextAlign.center,
            ),
            if (_prompt != null && _prompt!.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                '質問文はコピー済みです。ブラウザのChatGPTに貼り付けて送信してください。',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _openExternal,
              icon: const Icon(Icons.open_in_browser),
              label: const Text('ブラウザでChatGPTを開く'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _copyPrompt(chatGptCsvPrompt),
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('プリント→CSVの質問文をコピー'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ChatGPT'),
        actions: [
          if (controller != null) ...[
            IconButton(
              tooltip: '戻る',
              icon: const Icon(Icons.arrow_back),
              onPressed: () async {
                if (await controller.canGoBack()) controller.goBack();
              },
            ),
            IconButton(
              tooltip: '再読み込み',
              icon: const Icon(Icons.refresh),
              onPressed: controller.reload,
            ),
          ],
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'csv') _copyPrompt(chatGptCsvPrompt);
              if (v == 'external') _openExternal();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'csv', child: Text('プリント→CSVの質問文をコピー')),
              PopupMenuItem(value: 'external', child: Text('ブラウザで開く')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_prompt != null && _prompt!.isNotEmpty) _promptBar(),
          if (controller != null && _progress < 100)
            LinearProgressIndicator(value: _progress / 100),
          Expanded(
            child: controller == null
                ? _fallbackBody()
                : WebViewWidget(controller: controller),
          ),
        ],
      ),
    );
  }
}
