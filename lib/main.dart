import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

List<CameraDescription> cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cameras = await availableCameras();
  } catch (e) {
    cameras = [];
  }
  runApp(const CityMallApp());
}

class CityMallApp extends StatelessWidget {
  const CityMallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'سيتي مول - محاسبة',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF5F7FA),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          primary: const Color(0xFF1565C0),
          secondary: const Color(0xFFD32F2F),
        ),
      ),
      home: const WelcomeScreen(),
    );
  }
}

// ==================== شاشة الترحيب ====================
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0D47A1), Color(0xFF1E88E5)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, 8)),
                ],
              ),
              child: Image.asset('logo.png', width: 180, height: 180),
            ),
            const SizedBox(height: 30),
            const Text(
              'مرحباً بك في سيتي مول',
              style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
              textDirection: TextDirection.rtl,
            ),
            const SizedBox(height: 10),
            const Text(
              'برنامج محاسبة الشام كاش',
              style: TextStyle(color: Colors.white70, fontSize: 18),
              textDirection: TextDirection.rtl,
            ),
            const SizedBox(height: 40),
            const CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}

// ==================== الشاشة الرئيسية ====================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  double totalSyp = 0;
  double totalUsd = 0;
  int countSyp = 0;
  int countUsd = 0;
  bool isWorking = false;
  final Set<String> processedIds = {};

  Future<void> _startWorking() async {
    if (cameras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم يتم العثور على كاميرا في الجهاز')),
      );
      return;
    }
    setState(() {
      isWorking = true;
      totalSyp = 0;
      totalUsd = 0;
      countSyp = 0;
      countUsd = 0;
      processedIds.clear();
    });
  }

  Future<void> _stopWorking() async {
    setState(() {
      isWorking = false;
    });
    await _saveSession();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SummaryScreen(
          totalSyp: totalSyp,
          totalUsd: totalUsd,
          countSyp: countSyp,
          countUsd: countUsd,
        ),
      ),
    );
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    final sessionsJson = prefs.getStringList('sessions') ?? [];
    final session = {
      'date': DateTime.now().toIso8601String(),
      'totalSyp': totalSyp,
      'totalUsd': totalUsd,
      'countSyp': countSyp,
      'countUsd': countUsd,
    };
    sessionsJson.add(jsonEncode(session));
    await prefs.setStringList('sessions', sessionsJson);
  }

  void _onReceiptParsed(ParsedReceipt receipt) {
    if (receipt.transactionId.isNotEmpty && processedIds.contains(receipt.transactionId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذا الإشعار تم تصويره مسبقاً')),
      );
      return;
    }
    if (receipt.transactionId.isNotEmpty) processedIds.add(receipt.transactionId);

    setState(() {
      if (receipt.currency == 'SYP') {
        totalSyp += receipt.amount;
        countSyp++;
      } else {
        totalUsd += receipt.amount;
        countUsd++;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تمت إضافة ${receipt.currency} ${receipt.amount.toStringAsFixed(2)}'),
        backgroundColor: const Color(0xFF1565C0),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('logo.png', height: 36),
            const SizedBox(width: 10),
            const Text(
              'سيتي مول - المحاسبة',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: _currencyCard('الليرة السورية', 'SYP', totalSyp.toStringAsFixed(0), countSyp, const Color(0xFF1565C0))),
                const SizedBox(width: 12),
                Expanded(child: _currencyCard('الدولار', 'USD', totalUsd.toStringAsFixed(2), countUsd, const Color(0xFFD32F2F))),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: isWorking
                  ? CameraScreen(onParsed: _onReceiptParsed)
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset('logo.png', height: 120, opacity: const AlwaysStoppedAnimation(0.4)),
                          const SizedBox(height: 16),
                          const Text(
                            'اضغط على زر ابدأ لفتح الكاميرا\nوتصوير إشعارات الشام كاش',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 18, color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 64,
              child: ElevatedButton.icon(
                onPressed: isWorking ? _stopWorking : _startWorking,
                icon: Icon(isWorking ? Icons.stop_circle : Icons.play_circle_fill, size: 34),
                label: Text(
                  isWorking ? 'إيقاف' : 'ابدأ',
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isWorking ? const Color(0xFFD32F2F) : const Color(0xFF1565C0),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _currencyCard(String title, String code, String amount, int count, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.3), width: 2),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 4))],
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 6),
          Text('$code $amount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('الإشعارات: $count', style: const TextStyle(fontSize: 13, color: Colors.black54)),
        ],
      ),
    );
  }
}

// ==================== شاشة الكاميرا ====================
class CameraScreen extends StatefulWidget {
  final Function(ParsedReceipt) onParsed;
  const CameraScreen({super.key, required this.onParsed});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    if (cameras.isEmpty) return;
    final camera = cameras.first;
    _controller = CameraController(camera, ResolutionPreset.high, enableAudio: false);
    try {
      await _controller!.initialize();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (_controller == null || !_controller!.value.isInitialized || _isCapturing) return;
    setState(() => _isCapturing = true);
    try {
      final XFile file = await _controller!.takePicture();
      await _processImage(file.path);
    } catch (e) {
      debugPrint('Capture error: $e');
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<void> _processImage(String path) async {
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(path);
      final recognizedText = await textRecognizer.processImage(inputImage);
      final parsed = parseReceipt(recognizedText.text);
      if (parsed != null) {
        widget.onParsed(parsed);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('لم يتم التعرف على إشعار شام كاش في الصورة'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('OCR error: $e');
    } finally {
      await textRecognizer.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: CameraPreview(_controller!),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: _capture,
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: _isCapturing ? Colors.grey : const Color(0xFFD32F2F),
              shape: BoxShape.circle,
            ),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Icon(Icons.camera_alt, color: Colors.white, size: 32),
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text('صوّر الإشعار', style: TextStyle(color: Colors.black54)),
      ],
    );
  }
}

// ==================== نموذج الإشعار + التحليل ====================
class ParsedReceipt {
  final String currency;
  final double amount;
  final String transactionId;
  ParsedReceipt({required this.currency, required this.amount, required this.transactionId});
}

ParsedReceipt? parseReceipt(String text) {
  // تحديد العملة والمبلغ
  String currency = '';
  double amount = 0;

  final usdMatch = RegExp(r'USD\s*([0-9]+[.,]?[0-9]*)').firstMatch(text);
  final sypMatch = RegExp(r'SYP\s*([0-9,]+[.]?[0-9]*)').firstMatch(text);

  if (usdMatch != null) {
    currency = 'USD';
    amount = double.parse(usdMatch.group(1)!.replaceAll(',', '.'));
  } else if (sypMatch != null) {
    currency = 'SYP';
    amount = double.parse(sypMatch.group(1)!.replaceAll(',', ''));
  } else {
    return null;
  }

  // رقم العملية (9 أرقام تقريباً)
  String txId = '';
  final txMatch = RegExp(r'\b(\d{8,10})\b').firstMatch(text);
  if (txMatch != null) txId = txMatch.group(1)!;

  return ParsedReceipt(currency: currency, amount: amount, transactionId: txId);
}

// ==================== شاشة الملخص ====================
class SummaryScreen extends StatelessWidget {
  final double totalSyp;
  final double totalUsd;
  final int countSyp;
  final int countUsd;

  const SummaryScreen({
    super.key,
    required this.totalSyp,
    required this.totalUsd,
    required this.countSyp,
    required this.countUsd,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('ملخص الجلسة', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 10),
            _summaryCard(
              'الليرة السورية',
              'SYP ${totalSyp.toStringAsFixed(0)}',
              'عدد الإشعارات: $countSyp',
              const Color(0xFF1565C0),
            ),
            const SizedBox(height: 16),
            _summaryCard(
              'الدولار',
              'USD ${totalUsd.toStringAsFixed(2)}',
              'عدد الإشعارات: $countUsd',
              const Color(0xFFD32F2F),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.check_circle),
                label: const Text('تم', style: TextStyle(fontSize: 20)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1565C0),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(String title, String amount, String count, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4), width: 2),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 12),
          Text(amount, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(count, style: const TextStyle(fontSize: 16, color: Colors.black54)),
        ],
      ),
    );
  }
}
