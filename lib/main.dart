import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'chat_bubble.dart';
import 'theme.dart';

// Backend Server 1 adresi. Ileride degistirmek icin tek yer burasi.
const String baseUrl = "http://192.168.1.112:8000";

void main() {
  runApp(const RoboMunchApp());
}

class RoboMunchApp extends StatelessWidget {
  const RoboMunchApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RoboMunch',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();

  final List<ChatMessage> _messages = [];
  bool _sending = false;

  // Art Studio / gorsel uretimi durumu.
  bool _generatingImage = false;
  String? _imageUrl; // tam URL (baseUrl + image_url)
  String? _imageError;

  // Ses girisi (speech-to-text) durumu.
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _speechEnabled = false; // initialize basarili mi
  bool _isListening = false;
  String? _speechLocaleId; // tr_TR varsa onu, yoksa null (varsayilan)

  @override
  void dispose() {
    _promptController.dispose();
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  void _comingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature yakinda gelecek.')),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ------------------------------------------------------ SES GIRISI (MIKROFON)
  // Butona basinca dinlemeyi baslatir/durdurur; taninan metni chat input'a yazar.
  Future<void> _toggleListening() async {
    // Dinliyorsa durdur.
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    // Ilk kullanimda initialize (oturumda bir kez). Izin dialogu burada cikar.
    if (!_speechEnabled) {
      try {
        _speechEnabled = await _speech.initialize(
          onStatus: (status) {
            // Dinleme dogal yolla bitince gostergeyi kapat.
            if (status == 'done' || status == 'notListening') {
              if (mounted) setState(() => _isListening = false);
            }
          },
          onError: (err) {
            if (mounted) {
              setState(() => _isListening = false);
              _showSnack('Mikrofon hatasi: ${err.errorMsg}');
            }
          },
        );
      } catch (e) {
        _speechEnabled = false;
      }

      // Turkce destekleniyorsa locale'i ayarla, yoksa varsayilana dus.
      if (_speechEnabled) {
        try {
          final locales = await _speech.locales();
          final tr = locales.where((l) {
            final id = l.localeId.replaceAll('-', '_').toLowerCase();
            return id == 'tr_tr' || id.startsWith('tr');
          }).toList();
          _speechLocaleId = tr.isNotEmpty ? tr.first.localeId : null;
        } catch (_) {
          _speechLocaleId = null;
        }
      }
    }

    if (!_speechEnabled) {
      _showSnack(
        'Mikrofon kullanilamiyor: izin reddedildi veya konusma servisi yok. '
        'Ayarlardan mikrofon iznini acin.',
      );
      return;
    }

    // Dinlemeyi baslat; partial + final sonuclari chat input box'a yaz.
    setState(() => _isListening = true);
    await _speech.listen(
      listenOptions: stt.SpeechListenOptions(
        partialResults: true,
        localeId: _speechLocaleId,
      ),
      onResult: (result) {
        if (!mounted) return;
        setState(() {
          _chatController.text = result.recognizedWords;
          _chatController.selection = TextSelection.fromPosition(
            TextPosition(offset: _chatController.text.length),
          );
        });
      },
    );
  }

  void _scrollChatToBottom() {
    // Yeni baloncuk eklendikten sonra en alta kaydir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _chatController.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() {
      _messages.add(ChatMessage(text: text, isUser: true));
      _sending = true;
      _chatController.clear();
    });
    _scrollChatToBottom();

    final uri = Uri.parse("$baseUrl/api/chat");

    try {
      final response = await http
          .post(
            uri,
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"message": text}),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        try {
          final decoded = jsonDecode(utf8.decode(response.bodyBytes));
          final reply = decoded is Map ? decoded["reply"] : null;
          _addBotMessage(
            reply != null
                ? reply.toString()
                : "Beklenmeyen cevap govdesi: ${response.body}",
            isError: reply == null,
          );
        } on FormatException {
          _addBotMessage("Cevap JSON degil: ${response.body}", isError: true);
        }
      } else {
        _addBotMessage(
          "Sunucu hatasi: ${response.statusCode}\n${response.body}",
          isError: true,
        );
      }
    } on SocketException catch (e) {
      _addBotMessage(
        "Baglanti hatasi: sunucuya ulasilamadi.\nAdres: $baseUrl\nDetay: ${e.message}",
        isError: true,
      );
    } on TimeoutException {
      _addBotMessage(
        "Zaman asimi: 15 sn icinde cevap gelmedi.\nAdres: $baseUrl",
        isError: true,
      );
    } on http.ClientException catch (e) {
      _addBotMessage("HTTP istemci hatasi: ${e.message}", isError: true);
    } catch (e) {
      _addBotMessage("Bilinmeyen hata: $e", isError: true);
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  void _addBotMessage(String text, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage(text: text, isUser: false, isError: isError));
    });
    _scrollChatToBottom();
  }

  // ------------------------------------------------------- GORSEL URETIMI (PAINT)
  Future<void> _generateImage() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Once bir prompt yazin.')),
      );
      return;
    }
    if (_generatingImage) return;

    setState(() {
      _generatingImage = true;
      _imageError = null;
      _imageUrl = null;
    });

    final uri = Uri.parse("$baseUrl/api/generate-image");

    try {
      // HF API'ye gidip gorsel uretildigi icin chat'ten cok daha uzun bekleriz.
      final response = await http
          .post(
            uri,
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"prompt": prompt}),
          )
          .timeout(const Duration(seconds: 90));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final relative = decoded is Map ? decoded["image_url"] : null;
        if (relative is String && relative.isNotEmpty) {
          // image_url GORELI; tam URL'yi baseUrl ile kur.
          setState(() => _imageUrl = "$baseUrl$relative");
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Gorsel hazir.')),
            );
          }
        } else {
          setState(() => _imageError = "Beklenmeyen cevap: ${response.body}");
        }
      } else {
        // Backend hata durumlarinda {"detail": "..."} doner.
        String detail = "Sunucu hatasi: ${response.statusCode}";
        try {
          final decoded = jsonDecode(utf8.decode(response.bodyBytes));
          if (decoded is Map && decoded["detail"] != null) {
            detail = "${response.statusCode}: ${decoded["detail"]}";
          }
        } on FormatException {
          // detail cozulemezse varsayilan mesaj kalir.
        }
        setState(() => _imageError = detail);
      }
    } on SocketException catch (e) {
      setState(() => _imageError =
          "Baglanti hatasi: sunucuya ulasilamadi.\nDetay: ${e.message}");
    } on TimeoutException {
      setState(() =>
          _imageError = "Zaman asimi: 90 sn icinde gorsel gelmedi.");
    } on http.ClientException catch (e) {
      setState(() => _imageError = "HTTP istemci hatasi: ${e.message}");
    } catch (e) {
      setState(() => _imageError = "Bilinmeyen hata: $e");
    } finally {
      if (mounted) {
        setState(() => _generatingImage = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      // Klavye acilinca alttaki giris satiri klavyenin ustune itilsin.
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: const BoxDecoration(gradient: kBackgroundGradient),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Ust sabit bolge: header + Art Studio (dogal yukseklik, gorsel
              // makul bir maks. yukseklikle sinirli). Sayfa butunu kaymaz.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Header(),
                    const SizedBox(height: 16),
                    _buildArtStudio(),
                    const SizedBox(height: 16),
                    const _SectionTitle('Chat Studio'),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              // Chat output box: kalan alani kaplar ve KENDI ICINDE kayar.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildChatOutputBox(),
                ),
              ),
              const SizedBox(height: 8),
              // Alt kisim: chat giris satiri hep gorunur sekilde sabit.
              _buildChatInputRow(),
            ],
          ),
        ),
      ),
    );
  }

  // Image output box icerigi: bos / uretiliyor / hata / gorsel.
  Widget _buildImageOutputContent() {
    if (_generatingImage) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.accent),
            SizedBox(height: 12),
            Text('Uretiliyor...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    }

    if (_imageError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline,
                  size: 40, color: Colors.redAccent),
              const SizedBox(height: 8),
              Text(
                _imageError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.red.shade100, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (_imageUrl != null) {
      return Image.network(
        _imageUrl!,
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const Center(
            child: CircularProgressIndicator(color: AppColors.accent),
          );
        },
        errorBuilder: (context, error, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Gorsel yuklenemedi:\n$error',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.red.shade100, fontSize: 13),
            ),
          ),
        ),
      );
    }

    // Bos durum (placeholder).
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_outlined, size: 48, color: AppColors.accentSoft),
          SizedBox(height: 8),
          Text('Image output', style: TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- ART STUDIO
  Widget _buildArtStudio() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('Art Studio'),
        const SizedBox(height: 12),
        // Image output box — uretilen gorsel / durum gostergesi buraya gelir.
        // Gorsel cok buyumesin diye makul bir maks. yukseklik siniri.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.32,
          ),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.panelBorder),
              ),
              child: _buildImageOutputContent(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Prompt input box + Paint button (icine gomulu).
        Container(
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.panelBorder),
          ),
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _promptController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Type your prompt here.',
                    hintStyle: TextStyle(color: Colors.white54),
                  ),
                ),
              ),
              // Paint button — gorsel uretimini tetikler (uretim sirasinda pasif).
              IconButton(
                tooltip: 'Paint',
                onPressed: _generatingImage ? null : _generateImage,
                icon: _IconImage(
                  asset: 'assets/images/palette.png',
                  fallback: Icons.palette_outlined,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // colorize button — simdilik placeholder (PDF Task 2).
        SizedBox(
          height: 46,
          child: ElevatedButton(
            onPressed: () => _comingSoon('RGB -> grayscale (colorize)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.panel,
              foregroundColor: Colors.white,
              side: const BorderSide(color: AppColors.panelBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('colorize'),
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- CHAT STUDIO
  // Chat output box — kalan alani doldurur (parent Expanded) ve kendi icinde kayar.
  Widget _buildChatOutputBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.panel.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.panelBorder),
      ),
      child: _messages.isEmpty
          ? const Center(
              child: Text(
                'Sohbet burada gorunecek.\n"Send" ile mesaj gonderin.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54),
              ),
            )
          : ListView.builder(
              controller: _chatScrollController,
              itemCount: _messages.length,
              itemBuilder: (context, index) =>
                  ChatBubble(message: _messages[index]),
            ),
    );
  }

  // ----------------------------------------------------------- CHAT INPUT ROW
  // Ekranin altinda sabit duran giris satiri: mic (placeholder) + input + send.
  Widget _buildChatInputRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dinleme gostergesi (sadece kayit sirasinda gorunur).
          if (_isListening)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.fiber_manual_record, color: Colors.red, size: 12),
                  SizedBox(width: 6),
                  Text('Dinleniyor...',
                      style: TextStyle(color: Colors.redAccent)),
                ],
              ),
            ),
          Row(
            children: [
              // Voice input button — basinca dinlemeyi baslatir/durdurur.
              _RoundIconButton(
                tooltip: _isListening ? 'Dinleniyor (durdurmak icin bas)' : 'Voice input',
                color: _isListening ? Colors.red : null,
                onPressed: _toggleListening,
                child: _isListening
                    ? const Icon(Icons.mic, size: 22, color: Colors.white)
                    : _IconImage(
                        asset: 'assets/images/mic.png',
                        fallback: Icons.mic,
                        size: 22,
                      ),
              ),
          const SizedBox(width: 8),
          // Chat input box (kompakt).
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.panelBorder),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _chatController,
                style: const TextStyle(color: Colors.white),
                textInputAction: TextInputAction.send,
                minLines: 1,
                maxLines: 3,
                onSubmitted: (_) => _sendMessage(),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                  border: InputBorder.none,
                  hintText: 'Type your message here.',
                  hintStyle: TextStyle(color: Colors.white54),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Send message button — calisan tek aksiyon.
          _RoundIconButton(
            tooltip: 'Send',
            onPressed: _sending ? null : _sendMessage,
            child: _sending
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : _IconImage(
                    asset: 'assets/images/send.png',
                    fallback: Icons.send,
                    size: 22,
                  ),
          ),
            ],
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- HEADER
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'ROBO ',
              style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const Text(
              'MUNCH',
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(width: 10),
            ClipOval(
              child: Image.asset(
                'assets/images/portrait.png',
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.panel,
                  child: Icon(Icons.person, color: Colors.white70),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// -------------------------------------------------------------- SECTION TITLE
class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- ROUND ICON BUTTON
class _RoundIconButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? color;

  const _RoundIconButton({
    required this.child,
    required this.onPressed,
    required this.tooltip,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color ?? AppColors.panel,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.panelBorder),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ ICON IMAGE
/// Asset ikonu; bulunamazsa Material ikona duser.
class _IconImage extends StatelessWidget {
  final String asset;
  final IconData fallback;
  final double size;

  const _IconImage({
    required this.asset,
    required this.fallback,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      errorBuilder: (_, _, _) =>
          Icon(fallback, size: size, color: AppColors.accentSoft),
    );
  }
}
