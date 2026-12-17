import 'dart:io';
import 'dart:ui' as ui;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';

List<CameraDescription> cameras = [];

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
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        backgroundColor: Colors.white,
        selectedItemColor: const Color(0xFF1565C0),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.camera_alt), label: 'المحاسبة'),
          BottomNavigationBarItem(icon: Icon(Icons.folder), label: 'السجل'),
        ],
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
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('logo.png', height: 34),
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
                  ? CameraScreen(onReceiptReady: _onReceiptParsed)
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
            height: 64,
            width: 64,
            decoration: BoxDecoration(
              color: _isCapturing ? Colors.grey : const Color(0xFFD32F2F),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.camera_alt, color: Colors.white, size: 30),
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
        title: const Text('ملخص الجلسة', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 10),
            _summaryCard('الليرة السورية', 'SYP ${totalSyp.toStringAsFixed(0)}', 'عدد الإشعارات: $countSyp', const Color(0xFF1565C0)),
            const SizedBox(height: 16),
            _summaryCard('الدولار', 'USD ${totalUsd.toStringAsFixed(2)}', 'عدد الإشعارات: $countUsd', const Color(0xFFD32F2F)),
            const SizedBox(height: 16),
            _summaryCard('الصور الكلية', '$totalImages صورة', 'محفوظة في مجلد الجلسة', Colors.green),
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

// ==================== شاشة السجل ====================
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});
  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List<Map<String, dynamic>> sessions = [];

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('sessions') ?? [];
    setState(() {
      sessions = list.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
      sessions = sessions.reversed.toList();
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
        title: const Text('السجل', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: sessions.isEmpty
          ? const Center(child: Text('لا يوجد جلسات محفوظة', style: TextStyle(fontSize: 18, color: Colors.black54)))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: sessions.length,
              itemBuilder: (context, i) {
                final s = sessions[i];
                final date = DateTime.parse(s['date']);
                final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(date);
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    title: Text('جلسة: $dateStr', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      'سوري: ${s['totalSyp']} (${s['countSyp']} إشعار)\nدولار: ${s['totalUsd']} (${s['countUsd']} إشعار)\nصور: ${s['totalImages']}',
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _showDeleteDialog(i, s),
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SessionDetailScreen(session: s),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }

  void _showDeleteDialog(int idx, Map<String, dynamic> session) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الجلسة'),
        content: const Text('هل تريد حذف الجلسة وجميع صورها؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _deleteSession(idx, session);
            },
            child: const Text('حذف', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

// ==================== تفاصيل الجلسة ====================
class SessionDetailScreen extends StatelessWidget {
  final Map<String, dynamic> session;
  const SessionDetailScreen({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final folder = session['folder'] as String?;
    List<File> images = [];
    String report = '';
    if (folder != null) {
      final dir = Directory(folder);
      if (dir.existsSync()) {
        for (final f in dir.listSync()) {
          if (f is File && f.path.endsWith('.jpg')) images.add(f);
          if (f is File && f.path.endsWith('.txt')) report = f.readAsStringSync();
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('تفاصيل الجلسة', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (report.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.blue.withOpacity(0.3)),
                ),
                child: Text(
                  report,
                  style: const TextStyle(fontSize: 14, height: 1.6),
                  textDirection: ui.TextDirection.rtl,
                ),
              ),
            const SizedBox(height: 16),
            Text('الصور (${images.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: images.length,
              itemBuilder: (context, i) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(images[i], fit: BoxFit.cover),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
