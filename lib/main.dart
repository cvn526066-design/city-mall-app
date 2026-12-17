import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';

List<CameraDescription> cameras = [];

const List<String> adhkar = [
  'سبحان الله وبحمده، سبحان الله العظيم',
  'لا إله إلا الله وحده لا شريك له',
  'اللهم صلِّ وسلِّم على نبينا محمد',
  'أستغفر الله العظيم وأتوب إليه',
  'لا حول ولا قوة إلا بالله',
  'الحمد لله رب العالمين',
  'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر',
  'اللهم إني أسألك رزقاً حلالاً طيباً',
  'حسبي الله ونعم الوكيل',
  'اللهم بارك لنا فيما رزقتنا',
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'city_mall_session',
      channelName: 'جلسة المحاسبة',
      channelDescription: 'إشعار ثابت أثناء عمل الجلسة',
      channelImportance: NotificationChannelImportance.LOW,
      priority: NotificationPriority.LOW,
    ),
    iosNotificationOptions: const IOSNotificationOptions(),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.nothing(),
      autoRunOnBoot: false,
      allowWakeLock: true,
      allowWifiLock: false,
    ),
  );

  try {
    cameras = await availableCameras();
  } catch (_) {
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
        scaffoldBackgroundColor: const Color(0xFFF0F4F8),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          primary: const Color(0xFF1565C0),
          secondary: const Color(0xFFD32F2F),
        ),
        fontFamily: 'Cairo',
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
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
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
            colors: [Color(0xFF0D47A1), Color(0xFF1E88E5), Color(0xFF42A5F5)],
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
              style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
              textDirection: ui.TextDirection.rtl,
            ),
            const SizedBox(height: 10),
            const Text(
              'برنامج محاسبة الشام كاش',
              style: TextStyle(color: Colors.white70, fontSize: 18),
              textDirection: ui.TextDirection.rtl,
            ),
            const SizedBox(height: 40),
            const CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}

// ==================== الشاشة الرئيسية مع التنقل السفلي ====================
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final screens = [
      const HomeScreen(),
      const SessionsScreen(),
    ];
    return Scaffold(
      body: screens[_currentIndex],
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, -3))],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (i) => setState(() => _currentIndex = i),
          backgroundColor: Colors.white,
          selectedItemColor: const Color(0xFF1565C0),
          unselectedItemColor: Colors.grey,
          selectedFontSize: 13,
          unselectedFontSize: 12,
          type: BottomNavigationBarType.fixed,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.camera_alt), label: 'المحاسبة'),
            BottomNavigationBarItem(icon: Icon(Icons.folder_special), label: 'السجل'),
          ],
        ),
      ),
    );
  }
}

// ==================== شاشة المحاسبة ====================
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
  int totalImages = 0;
  bool isWorking = false;
  String? currentSessionFolder;
  final Set<String> processedIds = {};
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    _restoreState();
  }

  Future<void> _restoreState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedWorking = prefs.getBool('isWorking') ?? false;
    if (savedWorking) {
      setState(() {
        isWorking = true;
        totalSyp = prefs.getDouble('totalSyp') ?? 0;
        totalUsd = prefs.getDouble('totalUsd') ?? 0;
        countSyp = prefs.getInt('countSyp') ?? 0;
        countUsd = prefs.getInt('countUsd') ?? 0;
        totalImages = prefs.getInt('totalImages') ?? 0;
        currentSessionFolder = prefs.getString('currentSessionFolder');
      });
      final isRunning = await FlutterForegroundTask.isRunningService;
      if (!isRunning) {
        await FlutterForegroundTask.startService(
          serviceId: 100,
          notificationTitle: 'سيتي مول - الجلسة شغالة',
          notificationText: 'المحاسبة تعمل في الخلفية... اضغط لإيقاف الجلسة',
        );
      }
    }
    setState(() => _restored = true);
  }

  Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isWorking', isWorking);
    await prefs.setDouble('totalSyp', totalSyp);
    await prefs.setDouble('totalUsd', totalUsd);
    await prefs.setInt('countSyp', countSyp);
    await prefs.setInt('countUsd', countUsd);
    await prefs.setInt('totalImages', totalImages);
    await prefs.setString('currentSessionFolder', currentSessionFolder ?? '');
  }

  Future<void> _clearState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isWorking', false);
    await prefs.remove('totalSyp');
    await prefs.remove('totalUsd');
    await prefs.remove('countSyp');
    await prefs.remove('countUsd');
    await prefs.remove('totalImages');
    await prefs.remove('currentSessionFolder');
  }

  Future<void> _requestPermissions() async {
    await Permission.camera.request();
    await Permission.notification.request();
  }

  Future<void> _startWorking() async {
    await _requestPermissions();
    if (cameras.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لم يتم العثور على كاميرا')),
        );
      }
      return;
    }

    final baseDir = await getApplicationDocumentsDirectory();
    final ts = DateFormat('yyyy-MM-dd_HH-mm-ss').format(DateTime.now());
    final sessionDir = Directory('${baseDir.path}/sessions/session_$ts');
    await sessionDir.create(recursive: true);

    setState(() {
      currentSessionFolder = sessionDir.path;
      isWorking = true;
      totalSyp = 0;
      totalUsd = 0;
      countSyp = 0;
      countUsd = 0;
      totalImages = 0;
      processedIds.clear();
    });
    await _saveState();

    await FlutterForegroundTask.startService(
      serviceId: 100,
      notificationTitle: 'سيتي مول - الجلسة شغالة',
      notificationText: 'المحاسبة تعمل في الخلفية... اضغط لإيقاف الجلسة',
    );
  }

  Future<void> _stopWorking() async {
    if (!isWorking) return;
    await FlutterForegroundTask.stopService();
    await _saveSessionReport();
    setState(() => isWorking = false);
    await _clearState();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SummaryScreen(
          totalSyp: totalSyp,
          totalUsd: totalUsd,
          countSyp: countSyp,
          countUsd: countUsd,
          totalImages: totalImages,
          sessionFolder: currentSessionFolder,
        ),
      ),
    );
  }

  Future<void> _saveSessionReport() async {
    if (currentSessionFolder == null) return;
    final dir = Directory(currentSessionFolder!);
    if (!await dir.exists()) return;

    final now = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
    final report = '''
========================================
       سيتي مول - تقرير الجلسة
========================================
التاريخ: $now

--- الليرة السورية ---
عدد الإشعارات: $countSyp
المجموع: $totalSyp ل.س

--- الدولار ---
عدد الإشعارات: $countUsd
المجموع: $totalUsd دولار

--- الصور ---
عدد الصور الكلي: $totalImages

========================================
''';
    final file = File('${dir.path}/report.txt');
    await file.writeAsString(report);

    final meta = {
      'date': DateTime.now().toIso8601String(),
      'totalSyp': totalSyp,
      'totalUsd': totalUsd,
      'countSyp': countSyp,
      'countUsd': countUsd,
      'totalImages': totalImages,
      'folder': currentSessionFolder,
    };
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('sessions') ?? [];
    list.add(jsonEncode(meta));
    await prefs.setStringList('sessions', list);
  }

  Future<void> _onReceiptParsed(ParsedReceipt receipt, String imagePath) async {
    if (receipt.transactionId.isNotEmpty && processedIds.contains(receipt.transactionId)) {
      try { await File(imagePath).delete(); } catch (_) {}
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذا الإشعار مكرر، تم تجاهله')),
        );
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.receipt_long, color: Color(0xFF1565C0)),
            SizedBox(width: 8),
            Text('تأكيد الإشعار'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _confirmRow('العملة', receipt.currency == 'SYP' ? 'ليرة سورية (SYP)' : 'دولار (USD)'),
            _confirmRow('المبلغ', receipt.amount.toStringAsFixed(2)),
            _confirmRow('رقم العملية', receipt.transactionId.isEmpty ? 'غير مقروء' : receipt.transactionId),
            const SizedBox(height: 8),
            const Text('هل البيانات صحيحة؟', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إعادة المحاولة', style: TextStyle(color: Colors.red, fontSize: 16)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1565C0)),
            child: const Text('تم', style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (receipt.transactionId.isNotEmpty) processedIds.add(receipt.transactionId);
      if (currentSessionFolder != null) {
        final ts = DateFormat('HH-mm-ss-SSS').format(DateTime.now());
        final newPath = '$currentSessionFolder/img_$ts.jpg';
        try {
          await File(imagePath).copy(newPath);
        } catch (_) {}
      }
      setState(() {
        totalImages++;
        if (receipt.currency == 'SYP') {
          totalSyp += receipt.amount;
          countSyp++;
        } else {
          totalUsd += receipt.amount;
          countUsd++;
        }
      });
      await _saveState();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تمت إضافة ${receipt.currency} ${receipt.amount.toStringAsFixed(2)}'),
            backgroundColor: const Color(0xFF1565C0),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } else {
      try { await File(imagePath).delete(); } catch (_) {}
    }
  }

  Widget _confirmRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('$label: ', style: const TextStyle(color: Colors.black54)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_restored) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        elevation: 0,
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Image.asset('logo.png', height: 32),
            ),
            const SizedBox(width: 10),
            const Text(
              'سيتي مول - المحاسبة',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            const AdhkarBanner(),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _currencyCard('الليرة السورية', 'SYP', totalSyp.toStringAsFixed(0), countSyp, const Color(0xFF1565C0), const Color(0xFF42A5F5))),
                const SizedBox(width: 12),
                Expanded(child: _currencyCard('الدولار', 'USD', totalUsd.toStringAsFixed(2), countUsd, const Color(0xFFB71C1C), const Color(0xFFEF5350))),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: isWorking
                  ? CameraScreen(onReceiptReady: _onReceiptParsed)
                  : Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset('logo.png', height: 120, opacity: const AlwaysStoppedAnimation(0.35)),
                          const SizedBox(height: 16),
                          const Text(
                            'اضغط على زر ابدأ لفتح الكاميرا\nوتصوير إشعارات الشام كاش',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 17, color: Colors.black54),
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
                  elevation: 4,
                  shadowColor: Colors.black45,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _currencyCard(String title, String code, String amount, int count, Color color1, Color color2) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color1, color2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: color1.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 8),
          FittedBox(
            child: Text('$code $amount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.25),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('الإشعارات: $count', style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

// ==================== قسم الأذكار المتحرك ====================
class AdhkarBanner extends StatefulWidget {
  const AdhkarBanner({super.key});
  @override
  State<AdhkarBanner> createState() => _AdhkarBannerState();
}

class _AdhkarBannerState extends State<AdhkarBanner> {
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) {
        setState(() {
          _index = (_index + 1) % adhkar.length;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFE3F2FD), Color(0xFFBBDEFB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF90CAF9), width: 1.5),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome, color: Color(0xFF1565C0)),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 700),
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(begin: const Offset(0.2, 0), end: Offset.zero).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: Text(
                adhkar[_index],
                key: ValueKey<int>(_index),
                textAlign: TextAlign.center,
                textDirection: ui.TextDirection.rtl,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0D47A1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== شاشة الكاميرا ====================
class CameraScreen extends StatefulWidget {
  final Future<void> Function(ParsedReceipt, String) onReceiptReady;
  const CameraScreen({super.key, required this.onReceiptReady});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _controller?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (cameras.isEmpty) return;
    final camera = cameras.first;
    _controller = CameraController(camera, ResolutionPreset.high, enableAudio: false);
    try {
      await _controller!.initialize();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (_controller == null || !_controller!.value.isInitialized || _isCapturing) return;
    setState(() => _isCapturing = true);
    try {
      final XFile file = await _controller!.takePicture();
      await _processImage(file.path);
    } catch (_) {}
    finally {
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
        await widget.onReceiptReady(parsed, path);
      } else {
        try { await File(path).delete(); } catch (_) {}
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('لم يتم التعرف على إشعار شام كاش في الصورة'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (_) {}
    finally {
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
            height: 66,
            width: 66,
            decoration: BoxDecoration(
              color: _isCapturing ? Colors.grey : const Color(0xFFD32F2F),
              shape: BoxShape.circle,
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4))],
            ),
            child: const Icon(Icons.camera_alt, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 6),
        const Text('صوّر الإشعار', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w600)),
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
  final int totalImages;
  final String? sessionFolder;

  const SummaryScreen({
    super.key,
    required this.totalSyp,
    required this.totalUsd,
    required this.countSyp,
    required this.countUsd,
    required this.totalImages,
    required this.sessionFolder,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('ملخص الجلسة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 10),
            _summaryCard('الليرة السورية', 'SYP ${totalSyp.toStringAsFixed(0)}', 'عدد الإشعارات: $countSyp', const Color(0xFF1565C0), const Color(0xFF42A5F5)),
            const SizedBox(height: 16),
            _summaryCard('الدولار', 'USD ${totalUsd.toStringAsFixed(2)}', 'عدد الإشعارات: $countUsd', const Color(0xFFB71C1C), const Color(0xFFEF5350)),
            const SizedBox(height: 16),
            _summaryCard('الصور الكلية', '$totalImages صورة', 'محفوظة في مجلد الجلسة', const Color(0xFF2E7D32), const Color(0xFF66BB6A)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.check_circle),
                label: const Text('تم', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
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

  Widget _summaryCard(String title, String amount, String count, Color c1, Color c2) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [c1, c2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: c1.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 6))],
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 12),
          Text(amount, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.25), borderRadius: BorderRadius.circular(12)),
            child: Text(count, style: const TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

// ==================== شاشة السجل (مجلدات) ====================
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});
  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List<Map<String, dynamic>> sessions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('sessions') ?? [];
    setState(() {
      sessions = list.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
      sessions = sessions.reversed.toList();
      _loading = false;
    });
  }

  Future<void> _deleteSession(int idx, Map<String, dynamic> session) async {
    final folder = session['folder'] as String?;
    if (folder != null) {
      final dir = Directory(folder);
      if (await dir.exists()) await dir.delete(recursive: true);
    }
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('sessions') ?? [];
    final originalIdx = list.length - 1 - idx;
    list.removeAt(originalIdx);
    await prefs.setStringList('sessions', list);
    _loadSessions();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('السجل - المجلدات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : sessions.isEmpty
              ? _emptyState()
              : RefreshIndicator(
                  onRefresh: _loadSessions,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: sessions.length,
                    itemBuilder: (context, i) {
                      final s = sessions[i];
                      final date = DateTime.parse(s['date']);
                      final dateStr = DateFormat('yyyy-MM-dd').format(date);
                      final timeStr = DateFormat('HH:mm').format(date);
                      return _folderCard(i, s, dateStr, timeStr);
                    },
                  ),
                ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.folder_off, size: 80, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          const Text('لا يوجد جلسات محفوظة بعد', style: TextStyle(fontSize: 18, color: Colors.black54)),
          const SizedBox(height: 8),
          const Text('ابدأ جلسة جديدة وسيتم حفظها هنا تلقائياً', style: TextStyle(fontSize: 14, color: Colors.black38)),
        ],
      ),
    );
  }

  Widget _folderCard(int idx, Map<String, dynamic> s, String dateStr, String timeStr) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(18),
        color: Colors.white,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SessionDetailScreen(session: s)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF1565C0), Color(0xFF42A5F5)]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.folder_special, color: Colors.white, size: 32),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('جلسة $dateStr', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 3),
                      Text('الوقت: $timeStr', style: const TextStyle(fontSize: 13, color: Colors.black54)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _chip('سوري ${s['totalSyp']}', const Color(0xFF1565C0)),
                          _chip('دولار ${s['totalUsd']}', const Color(0xFFD32F2F)),
                          _chip('${s['totalImages']} صورة', const Color(0xFF2E7D32)),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => _showDeleteDialog(idx, s),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
    );
  }

  void _showDeleteDialog(int idx, Map<String, dynamic> session) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('حذف الجلسة'),
          ],
        ),
        content: const Text('هل تريد حذف الجلسة وجميع صورها؟ لا يمكن التراجع!'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              _deleteSession(idx, session);
            },
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ==================== تفاصيل الجلسة (تقرير + صور) ====================
class SessionDetailScreen extends StatelessWidget {
  final Map<String, dynamic> session;
  const SessionDetailScreen({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final folder = session['folder'] as String?;
    List<File> images = [];
    if (folder != null) {
      final dir = Directory(folder);
      if (dir.existsSync()) {
        for (final f in dir.listSync()) {
          if (f is File && f.path.endsWith('.jpg')) images.add(f);
        }
      }
    }
    images.sort((a, b) => a.path.compareTo(b.path));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('تفاصيل الجلسة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildReportCard(),
            const SizedBox(height: 18),
            Row(
              children: [
                const Icon(Icons.photo_library, color: Color(0xFF1565C0)),
                const SizedBox(width: 8),
                Text('الصور (${images.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 10),
            images.isEmpty
                ? const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('لا يوجد صور')))
                : GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: images.length,
                    itemBuilder: (context, i) {
                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => _FullImageScreen(image: images[i], index: i + 1),
                            ),
                          );
                        },
                        child: Hero(
                          tag: 'img_${images[i].path}',
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.file(images[i], fit: BoxFit.cover),
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.6),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text('#${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard() {
    final date = DateTime.parse(session['date']);
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(date);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF1565C0).withOpacity(0.25), width: 1.5),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12, offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFF1565C0), Color(0xFF42A5F5)]),
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Column(
              children: [
                const Icon(Icons.receipt_long, color: Colors.white, size: 36),
                const SizedBox(height: 6),
                const Text('تقرير الجلسة', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(dateStr, style: const TextStyle(color: Colors.white70, fontSize: 14)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _reportRow('عدد إشعارات السوري', '${session['countSyp']}', const Color(0xFF1565C0)),
                _reportDivider(),
                _reportRow('مجموع السوري', '${session['totalSyp']} ل.س', const Color(0xFF1565C0)),
                _reportDivider(),
                _reportRow('عدد إشعارات الدولار', '${session['countUsd']}', const Color(0xFFD32F2F)),
                _reportDivider(),
                _reportRow('مجموع الدولار', '${session['totalUsd']} \$', const Color(0xFFD32F2F)),
                _reportDivider(),
                _reportRow('عدد الصور الكلي', '${session['totalImages']}', const Color(0xFF2E7D32)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 15, color: Colors.black54)),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _reportDivider() => Divider(color: Colors.grey.withOpacity(0.25), height: 1);
}

// ==================== عرض الصورة بحجم كامل ====================
class _FullImageScreen extends StatelessWidget {
  final File image;
  final int index;
  const _FullImageScreen({required this.image, required this.index});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('صورة #$index', style: const TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: Center(
        child: Hero(
          tag: 'img_${image.path}',
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Image.file(image, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
