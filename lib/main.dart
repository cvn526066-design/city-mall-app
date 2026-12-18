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
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:local_auth/local_auth.dart';
import 'package:hijri/hijri_calendar.dart';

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

class ReceiptItem {
  final String currency;
  final double amount;
  final String transactionId;
  final DateTime dateTime;
  final String imagePath;
  final String note;

  ReceiptItem({
    required this.currency,
    required this.amount,
    required this.transactionId,
    required this.dateTime,
    required this.imagePath,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'currency': currency,
        'amount': amount,
        'transactionId': transactionId,
        'dateTime': dateTime.toIso8601String(),
        'imagePath': imagePath,
        'note': note,
      };

  factory ReceiptItem.fromJson(Map<String, dynamic> j) => ReceiptItem(
        currency: j['currency'],
        amount: (j['amount'] as num).toDouble(),
        transactionId: j['transactionId'] ?? '',
        dateTime: DateTime.parse(j['dateTime']),
        imagePath: j['imagePath'] ?? '',
        note: j['note'] ?? '',
      );
}

final ValueNotifier<bool> isDarkMode = ValueNotifier(false);
final LocalAuthentication localAuth = LocalAuthentication();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  isDarkMode.value = prefs.getBool('darkMode') ?? false;
  HijriCalendar.setLocal('ar');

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
    return ValueListenableBuilder<bool>(
      valueListenable: isDarkMode,
      builder: (context, dark, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'ShamCash CityMall',
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF0F4F8),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1565C0),
              primary: const Color(0xFF1565C0),
              secondary: const Color(0xFFD32F2F),
            ),
            fontFamily: 'Cairo',
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF121212),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1565C0),
              primary: const Color(0xFF42A5F5),
              secondary: const Color(0xFFEF5350),
              brightness: Brightness.dark,
            ),
            fontFamily: 'Cairo',
          ),
          home: const PinLockScreen(),
        );
      },
    );
  }
}

// ==================== شاشة القفل (بصمة تلقائية + PIN) ====================
class PinLockScreen extends StatefulWidget {
  const PinLockScreen({super.key});
  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  String _pin = '';
  String _savedPin = '';
  bool _showSetup = false;
  String _setupPin = '';
  String _setupConfirm = '';
  bool _biometricAttempted = false;

  @override
  void initState() {
    super.initState();
    _loadPin();
  }

  Future<void> _loadPin() async {
    final prefs = await SharedPreferences.getInstance();
    final pin = prefs.getString('appPin') ?? '';
    setState(() {
      _savedPin = pin;
      _showSetup = pin.isEmpty;
    });
    if (pin.isNotEmpty && !_biometricAttempted) {
      _biometricAttempted = true;
      // إعطاء وقت بسيط للشاشة تظهر ثم طلب البصمة
      Future.delayed(const Duration(milliseconds: 300), _tryBiometric);
    }
  }

  Future<void> _savePin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('appPin', _setupPin);
    setState(() {
      _savedPin = _setupPin;
      _showSetup = false;
    });
    _openApp();
  }

  void _openApp() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    );
  }

  Future<void> _tryBiometric() async {
    try {
      final canAuth = await localAuth.canCheckBiometrics;
      final isSupported = await localAuth.isDeviceSupported();
      if (canAuth && isSupported) {
        final authenticated = await localAuth.authenticate(
          localizedReason: 'ضع إصبعك لفتح التطبيق',
          options: const AuthenticationOptions(
            biometricOnly: true,
            stickyAuth: true,
            useErrorDialogs: false,
            sensitiveTransaction: false,
          ),
        );
        if (authenticated && mounted) _openApp();
      }
    } catch (_) {}
  }

  void _onDigit(String d) {
    setState(() {
      if (_showSetup) {
        if (_setupPin.length < 4) {
          _setupPin += d;
        } else if (_setupConfirm.length < 4) {
          _setupConfirm += d;
        }
      } else {
        if (_pin.length < 4) _pin += d;
        if (_pin.length == 4) {
          if (_pin == _savedPin) {
            _openApp();
          } else {
            setState(() => _pin = '');
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('رمز خاطئ!'), backgroundColor: Colors.red),
            );
          }
        }
      }
    });
    if (_showSetup && _setupPin.length == 4 && _setupConfirm.length == 4) {
      if (_setupPin == _setupConfirm) {
        _savePin();
      } else {
        setState(() {
          _setupPin = '';
          _setupConfirm = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرمزين غير متطابقين!'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _digit(String d) {
    return GestureDetector(
      onTap: () => _onDigit(d),
      child: Container(
        width: 70,
        height: 70,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3))],
        ),
        alignment: Alignment.center,
        child: Text(d, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _showSetup ? 'أدخل رمز PIN جديد (4 أرقام)' : 'ضع إصبعك أو أدخل الرمز';
    final filled = _showSetup ? (_setupPin.length + _setupConfirm.length) : _pin.length;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0D47A1), Color(0xFF1E88E5)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                child: Image.asset('logo.png', height: 100),
              ),
              const SizedBox(height: 24),
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (i) {
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < filled ? Colors.white : Colors.white30,
                    ),
                  );
                }),
              ),
              const SizedBox(height: 32),
              if (!_showSetup)
                GestureDetector(
                  onTap: _tryBiometric,
                  child: const Icon(Icons.fingerprint, color: Colors.white, size: 56),
                ),
              const SizedBox(height: 16),
              for (var row in [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
                ['', '0', '⌫'],
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: row.map((d) {
                      if (d.isEmpty) return const SizedBox(width: 70, height: 70);
                      if (d == '⌫') {
                        return GestureDetector(
                          onTap: () => setState(() {
                            if (_showSetup) {
                              if (_setupConfirm.isNotEmpty) {
                                _setupConfirm = _setupConfirm.substring(0, _setupConfirm.length - 1);
                              } else if (_setupPin.isNotEmpty) {
                                _setupPin = _setupPin.substring(0, _setupPin.length - 1);
                              }
                            } else if (_pin.isNotEmpty) {
                              _pin = _pin.substring(0, _pin.length - 1);
                            }
                          }),
                          child: Container(
                            width: 70,
                            height: 70,
                            alignment: Alignment.center,
                            child: const Icon(Icons.backspace_outlined, color: Colors.white, size: 30),
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _digit(d),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== شاشة الترحيب ====================
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..forward();
    _scale = Tween<double>(begin: 0.5, end: 1.0).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));
    _fade = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeIn));
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
        );
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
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
            ScaleTransition(
              scale: _scale,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, 8))],
                ),
                child: Image.asset('logo.png', width: 180, height: 180),
              ),
            ),
            const SizedBox(height: 30),
            FadeTransition(
              opacity: _fade,
              child: const Text(
                'مرحباً بك في سيتي مول',
                style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                textDirection: ui.TextDirection.rtl,
              ),
            ),
            const SizedBox(height: 10),
            FadeTransition(
              opacity: _fade,
              child: const Text(
                'برنامج محاسبة الشام كاش',
                style: TextStyle(color: Colors.white70, fontSize: 18),
                textDirection: ui.TextDirection.rtl,
              ),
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
          selectedItemColor: Theme.of(context).colorScheme.primary,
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
  DateTime? sessionStartTime;
  final Set<String> processedIds = {};
  final List<ReceiptItem> currentReceipts = [];
  bool _restored = false;
  String _sessionLabel = '';
  bool _pulse = false;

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
        _sessionLabel = prefs.getString('sessionLabel') ?? '';
        final startStr = prefs.getString('sessionStartTime');
        if (startStr != null && startStr.isNotEmpty) {
          sessionStartTime = DateTime.tryParse(startStr);
        }
        final receiptsStr = prefs.getString('currentReceipts');
        if (receiptsStr != null && receiptsStr.isNotEmpty) {
          final List<dynamic> decoded = jsonDecode(receiptsStr);
          currentReceipts.clear();
          currentReceipts.addAll(decoded.map((e) => ReceiptItem.fromJson(e as Map<String, dynamic>)));
        }
      });
      final isRunning = await FlutterForegroundTask.isRunningService;
      if (!isRunning) {
        await FlutterForegroundTask.startService(
          serviceId: 100,
          notificationTitle: 'سيتي مول - الجلسة شغالة',
          notificationText: 'سوري: $totalSyp | دولار: ${totalUsd.toStringAsFixed(2)}',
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
    await prefs.setString('sessionStartTime', sessionStartTime?.toIso8601String() ?? '');
    await prefs.setString('sessionLabel', _sessionLabel);
    await prefs.setString('currentReceipts', jsonEncode(currentReceipts.map((e) => e.toJson()).toList()));
    if (isWorking) {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'سيتي مول - الجلسة شغالة',
        notificationText: 'سوري: ${totalSyp.toStringAsFixed(0)} | دولار: ${totalUsd.toStringAsFixed(2)} | إشعارات: ${countSyp + countUsd}',
      );
    }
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
    await prefs.remove('sessionStartTime');
    await prefs.remove('sessionLabel');
    await prefs.remove('currentReceipts');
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
    final now = DateTime.now();
    final ts = DateFormat('yyyy-MM-dd_HH-mm-ss').format(now);
    final sessionDir = Directory('${baseDir.path}/sessions/session_$ts');
    await sessionDir.create(recursive: true);

    setState(() {
      currentSessionFolder = sessionDir.path;
      sessionStartTime = now;
      isWorking = true;
      totalSyp = 0;
      totalUsd = 0;
      countSyp = 0;
      countUsd = 0;
      totalImages = 0;
      processedIds.clear();
      currentReceipts.clear();
    });
    await _saveState();

    await FlutterForegroundTask.startService(
      serviceId: 100,
      notificationTitle: 'سيتي مول - الجلسة شغالة',
      notificationText: 'سوري: 0 | دولار: 0.00 | إشعارات: 0',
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

    final now = DateTime.now();
    final dateStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(now);

    final report = '''
========================================
       سيتي مول - تقرير الجلسة
========================================
التاريخ: $dateStr
وقت البدء: ${sessionStartTime != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(sessionStartTime!) : '-'}
اسم الجلسة: ${_sessionLabel.isEmpty ? '-' : _sessionLabel}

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
      'date': now.toIso8601String(),
      'sessionStart': sessionStartTime?.toIso8601String() ?? now.toIso8601String(),
      'totalSyp': totalSyp,
      'totalUsd': totalUsd,
      'countSyp': countSyp,
      'countUsd': countUsd,
      'totalImages': totalImages,
      'folder': currentSessionFolder,
      'label': _sessionLabel,
      'receipts': currentReceipts.map((e) => e.toJson()).toList(),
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

    final amountCtrl = TextEditingController(text: receipt.amount.toStringAsFixed(2));
    final txCtrl = TextEditingController(text: receipt.transactionId);
    final noteCtrl = TextEditingController();
    String selectedCurrency = receipt.currency;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.receipt_long, color: Color(0xFF1565C0)),
              SizedBox(width: 8),
              Text('تأكيد الإشعار'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('العملة:'),
                const SizedBox(height: 6),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('ليرة سورية'),
                      selected: selectedCurrency == 'SYP',
                      onSelected: (_) => setLocal(() => selectedCurrency = 'SYP'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('دولار'),
                      selected: selectedCurrency == 'USD',
                      onSelected: (_) => setLocal(() => selectedCurrency = 'USD'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ (يمكن التعديل)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: txCtrl,
                  decoration: const InputDecoration(
                    labelText: 'رقم العملية',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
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
      ),
    );

    if (confirmed == true) {
      final finalAmount = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? receipt.amount;
      final finalTx = txCtrl.text.trim();
      final finalNote = noteCtrl.text.trim();

      if (finalTx.isNotEmpty) processedIds.add(finalTx);

      String savedPath = '';
      if (currentSessionFolder != null) {
        final ts = DateFormat('HH-mm-ss-SSS').format(DateTime.now());
        savedPath = '$currentSessionFolder/img_$ts.jpg';
        try {
          await File(imagePath).copy(savedPath);
        } catch (_) {
          savedPath = imagePath;
        }
      }

      setState(() {
        totalImages++;
        if (selectedCurrency == 'SYP') {
          totalSyp += finalAmount;
          countSyp++;
        } else {
          totalUsd += finalAmount;
          countUsd++;
        }
        _pulse = true;
        currentReceipts.add(ReceiptItem(
          currency: selectedCurrency,
          amount: finalAmount,
          transactionId: finalTx,
          dateTime: DateTime.now(),
          imagePath: savedPath,
          note: finalNote,
        ));
      });
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) setState(() => _pulse = false);
      });

      await _saveState();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تمت إضافة $selectedCurrency ${finalAmount.toStringAsFixed(2)} ✅'),
            backgroundColor: const Color(0xFF2E7D32),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } else {
      try { await File(imagePath).delete(); } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_restored) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final dateStr = DateFormat('yyyy/MM/dd').format(DateTime.now());
    final dayName = _arabicDayName(DateTime.now().weekday);
    final hijri = HijriCalendar.now();
    final hijriStr = '${hijri.hYear}/${hijri.hMonth.toString().padLeft(2, '0')}/${hijri.hDay.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        elevation: 0,
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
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
        actions: [
          IconButton(
            icon: Icon(isDarkMode.value ? Icons.light_mode : Icons.dark_mode, color: Colors.white),
            onPressed: () async {
              isDarkMode.value = !isDarkMode.value;
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('darkMode', isDarkMode.value);
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.calendar_month, color: Colors.white70, size: 14),
                            const SizedBox(width: 4),
                            FittedBox(
                              child: Text(
                                dayName,
                                style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            dateStr,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'هـ: $hijriStr',
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  flex: 2,
                  child: AdhkarBanner(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AnimatedScale(
                    scale: _pulse ? 1.05 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: _currencyCard('الليرة السورية', 'SYP', totalSyp.toStringAsFixed(0), countSyp, const Color(0xFF1565C0), const Color(0xFF42A5F5)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedScale(
                    scale: _pulse ? 1.05 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: _currencyCard('الدولار', 'USD', totalUsd.toStringAsFixed(2), countUsd, const Color(0xFFB71C1C), const Color(0xFFEF5350)),
                  ),
                ),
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

  String _arabicDayName(int weekday) {
    const names = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return names[weekday - 1];
  }

  Widget _currencyCard(String title, String code, String amount, int count, Color color1, Color color2) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color1, color2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: color1.withOpacity(0.35), blurRadius: 12, offset: const Offset(0, 6))],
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
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.25), borderRadius: BorderRadius.circular(10)),
            child: Text('الإشعارات: $count', style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

// ==================== الأذكار ====================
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
      if (mounted) setState(() => _index = (_index + 1) % adhkar.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark ? [const Color(0xFF1E3A5F), const Color(0xFF0D253F)] : [const Color(0xFFE3F2FD), const Color(0xFFBBDEFB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? const Color(0xFF42A5F5).withOpacity(0.3) : const Color(0xFF90CAF9), width: 1.5),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome, color: isDark ? const Color(0xFF90CAF9) : const Color(0xFF1565C0), size: 20),
          const SizedBox(width: 8),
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
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFFBBDEFB) : const Color(0xFF0D47A1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== الكاميرا (مع الفلاش + جودة عالية + مؤشر تحميل) ====================
class CameraScreen extends StatefulWidget {
  final Future<void> Function(ParsedReceipt, String) onReceiptReady;
  const CameraScreen({super.key, required this.onReceiptReady});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _isCapturing = false;
  bool _flashOn = false;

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
    _controller = CameraController(
      camera,
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await _controller!.initialize();
      try {
        await _controller!.setFocusMode(FocusMode.auto);
      } catch (_) {}
      try {
        await _controller!.setExposureMode(ExposureMode.auto);
      } catch (_) {}
      if (_flashOn) {
        await _controller!.setFlashMode(FlashMode.torch);
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _toggleFlash() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    setState(() => _flashOn = !_flashOn);
    try {
      await _controller!.setFlashMode(_flashOn ? FlashMode.torch : FlashMode.off);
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
      try {
        await _controller!.setFocusMode(FocusMode.auto);
      } catch (_) {}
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
              content: Text('لم يتم التعرف على إشعار شام كاش في الصورة، قرّب الكاميرا وحاول مرة تانية'),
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
    final previewSize = _controller!.value.previewSize;
    return Column(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 6))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SizedBox.expand(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: previewSize != null ? previewSize.height : 1080,
                        height: previewSize != null ? previewSize.width : 1920,
                        child: CameraPreview(_controller!),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: GestureDetector(
                      onTap: _toggleFlash,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _flashOn ? Colors.amber : Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _flashOn ? Icons.flash_on : Icons.flash_off,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                  if (_isCapturing)
                    Container(
                      color: Colors.black54,
                      child: const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(color: Colors.white),
                            SizedBox(height: 12),
                            Text(
                              'جاري قراءة الإشعار...',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _isCapturing ? null : _capture,
          child: Container(
            height: 74,
            width: 74,
            decoration: BoxDecoration(
              color: _isCapturing ? Colors.grey : const Color(0xFFD32F2F),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 6))],
            ),
            child: _isCapturing
                ? const Padding(
                    padding: EdgeInsets.all(18),
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                  )
                : const Icon(Icons.camera_alt, color: Colors.white, size: 34),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _isCapturing ? 'جاري المعالجة...' : 'صوّر الإشعار',
          style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

// ==================== تحليل الإشعار ====================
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

// ==================== الملخص ====================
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

// ==================== السجل ====================
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});
  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List<Map<String, dynamic>> sessions = [];
  bool _loading = true;
  String _searchQuery = '';
  String _filterCurrency = 'all';
  DateTime? _filterDate;
  double? _minAmount;
  double? _maxAmount;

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

  List<Map<String, dynamic>> get _filteredSessions {
    return sessions.where((s) {
      final date = DateTime.parse(s['date']);
      if (_filterDate != null) {
        if (date.year != _filterDate!.year || date.month != _filterDate!.month || date.day != _filterDate!.day) {
          return false;
        }
      }
      if (_filterCurrency == 'SYP' && ((s['countSyp'] ?? 0) as int) == 0) return false;
      if (_filterCurrency == 'USD' && ((s['countUsd'] ?? 0) as int) == 0) return false;

      final receipts = (s['receipts'] ?? []) as List;
      if (_minAmount != null || _maxAmount != null) {
        final matchAmount = receipts.any((r) {
          final amt = (r['amount'] as num).toDouble();
          if (_minAmount != null && amt < _minAmount!) return false;
          if (_maxAmount != null && amt > _maxAmount!) return false;
          return true;
        });
        if (!matchAmount) return false;
      }

      if (_searchQuery.isNotEmpty) {
        final match = receipts.any((r) =>
            (r['transactionId'] ?? '').toString().contains(_searchQuery) ||
            (r['note'] ?? '').toString().contains(_searchQuery));
        if (!match && !s['date'].toString().contains(_searchQuery) && !(s['label'] ?? '').toString().contains(_searchQuery)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> _deleteSession(Map<String, dynamic> session) async {
    final folder = session['folder'] as String?;
    if (folder != null) {
      final dir = Directory(folder);
      if (await dir.exists()) await dir.delete(recursive: true);
    }
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('sessions') ?? [];
    final idx = sessions.indexOf(session);
    final originalIdx = list.length - 1 - idx;
    if (originalIdx >= 0 && originalIdx < list.length) list.removeAt(originalIdx);
    await prefs.setStringList('sessions', list);
    _loadSessions();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _filterDate = picked);
  }

  Future<void> _pickAmountRange() async {
    final minCtrl = TextEditingController(text: _minAmount?.toString() ?? '');
    final maxCtrl = TextEditingController(text: _maxAmount?.toString() ?? '');
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فلترة بالمبلغ'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: minCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'من')),
            TextField(controller: maxCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'إلى')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تطبيق')),
        ],
      ),
    );
    if (res == true) {
      setState(() {
        _minAmount = double.tryParse(minCtrl.text);
        _maxAmount = double.tryParse(maxCtrl.text);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSessions;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('السجل - المجلدات', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'بحث برقم العملية / ملاحظة / اسم الجلسة...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Theme.of(context).cardColor,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip('الكل', 'all'),
                      const SizedBox(width: 6),
                      _filterChip('سوري', 'SYP'),
                      const SizedBox(width: 6),
                      _filterChip('دولار', 'USD'),
                      const SizedBox(width: 10),
                      ActionChip(
                        avatar: const Icon(Icons.calendar_today, size: 16),
                        label: Text(_filterDate == null ? 'التاريخ' : DateFormat('yyyy/MM/dd').format(_filterDate!)),
                        onPressed: _pickDate,
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        avatar: const Icon(Icons.attach_money, size: 16),
                        label: const Text('المبلغ'),
                        onPressed: _pickAmountRange,
                      ),
                      if (_filterDate != null || _minAmount != null || _maxAmount != null)
                        IconButton(
                          icon: const Icon(Icons.clear_all, color: Colors.red),
                          onPressed: () => setState(() {
                            _filterDate = null;
                            _minAmount = null;
                            _maxAmount = null;
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? _emptyState()
                    : RefreshIndicator(
                        onRefresh: _loadSessions,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: filtered.length,
                          itemBuilder: (context, i) {
                            final s = filtered[i];
                            final date = DateTime.parse(s['date']);
                            return _folderCard(s, date);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final selected = _filterCurrency == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filterCurrency = value),
      selectedColor: const Color(0xFF1565C0).withOpacity(0.2),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.folder_off, size: 80, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          const Text('لا يوجد جلسات محفوظة', style: TextStyle(fontSize: 18, color: Colors.black54)),
          const SizedBox(height: 8),
          const Text('ابدأ جلسة جديدة وسيتم حفظها هنا تلقائياً', style: TextStyle(fontSize: 14, color: Colors.black38)),
        ],
      ),
    );
  }

  Widget _folderCard(Map<String, dynamic> s, DateTime date) {
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    final timeStr = DateFormat('HH:mm').format(date);
    final label = (s['label'] ?? '') as String;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(18),
        color: Theme.of(context).cardColor,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SessionDetailScreen(session: s)),
            ).then((_) => _loadSessions());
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
                      Text(
                        label.isEmpty ? 'جلسة $dateStr' : '$label - $dateStr',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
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
                  onPressed: () => _showDeleteDialog(s),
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

  void _showDeleteDialog(Map<String, dynamic> session) {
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
              _deleteSession(session);
            },
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ==================== تفاصيل الجلسة + PDF (جدولين + صور منفصلة) ====================
class SessionDetailScreen extends StatefulWidget {
  final Map<String, dynamic> session;
  const SessionDetailScreen({super.key, required this.session});

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  List<File> images = [];
  List<ReceiptItem> receipts = [];
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    final folder = widget.session['folder'] as String?;
    if (folder != null) {
      final dir = Directory(folder);
      if (dir.existsSync()) {
        for (final f in dir.listSync()) {
          if (f is File && f.path.endsWith('.jpg')) images.add(f);
        }
      }
    }
    images.sort((a, b) => a.path.compareTo(b.path));
    final rList = (widget.session['receipts'] ?? []) as List;
    receipts = rList.map((e) => ReceiptItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _exportAndSharePdf() async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      final pdf = await _buildPdf();
      final dir = await getTemporaryDirectory();
      final ts = DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now());
      final file = File('${dir.path}/تقرير_سيتي_مول_$ts.pdf');
      await file.writeAsBytes(await pdf.save());

      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'تقرير جلسة سيتي مول - ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse(widget.session['date']))}',
        subject: 'تقرير جلسة سيتي مول',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في التصدير: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<pw.Document> _buildPdf() async {
    final doc = pw.Document();

    final fontData = await rootBundle.load('Cairo-Regular.ttf');
    final arabicFont = pw.Font.ttf(fontData);
    final theme = pw.ThemeData.withFont(base: arabicFont, bold: arabicFont);

    final sypReceipts = receipts.where((r) => r.currency == 'SYP').toList();
    final usdReceipts = receipts.where((r) => r.currency == 'USD').toList();

    pw.MemoryImage? logoImg;
    try {
      final bytes = await rootBundle.load('logo.png');
      logoImg = pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {}

    final Map<String, pw.MemoryImage> imagesCache = {};
    for (final r in receipts) {
      if (r.imagePath.isNotEmpty) {
        final f = File(r.imagePath);
        if (f.existsSync()) {
          try {
            imagesCache[r.imagePath] = pw.MemoryImage(await f.readAsBytes());
          } catch (_) {}
        }
      }
    }

    final date = DateTime.parse(widget.session['date']);
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(date);
    final startDate = widget.session['sessionStart'] != null
        ? DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse(widget.session['sessionStart']))
        : dateStr;

    pw.Widget buildTable(List<ReceiptItem> list, String currencyLabel) {
      final rows = <pw.TableRow>[];
      rows.add(pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
        children: [
          _cell('#', header: true),
          _cell('التاريخ والوقت', header: true),
          _cell('المبلغ', header: true),
          _cell('ملاحظة', header: true),
          _cell('الصورة', header: true),
        ],
      ));
      for (int i = 0; i < list.length; i++) {
        final r = list[i];
        final timeStr = DateFormat('HH:mm').format(r.dateTime);
        final dateOnly = DateFormat('yyyy-MM-dd').format(r.dateTime);
        final img = imagesCache[r.imagePath];
        rows.add(pw.TableRow(
          children: [
            _cell('${i + 1}'),
            _cell('$timeStr\n$dateOnly'),
            _cell(currencyLabel == 'USD'
                ? '\$${r.amount.toStringAsFixed(2)}'
                : '${r.amount.toStringAsFixed(0)} ل.س'),
            _cell(r.note.isEmpty ? '-' : r.note),
            pw.Padding(
              padding: const pw.EdgeInsets.all(2),
              child: img != null
                  ? pw.Image(img, width: 40, height: 40, fit: pw.BoxFit.cover)
                  : pw.Text('مرفقة', style: const pw.TextStyle(fontSize: 8)),
            ),
          ],
        ));
      }
      return pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        columnWidths: const {
          0: pw.FlexColumnWidth(0.5),
          1: pw.FlexColumnWidth(1.5),
          2: pw.FlexColumnWidth(1.1),
          3: pw.FlexColumnWidth(1.2),
          4: pw.FlexColumnWidth(0.7),
        },
        children: rows,
      );
    }

    final label = (widget.session['label'] ?? '') as String;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        theme: theme,
        textDirection: pw.TextDirection.rtl,
        build: (ctx) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
            child: pw.Row(
              children: [
                if (logoImg != null) pw.Image(logoImg, width: 40, height: 40),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text('تقرير جرد شام كاش - سيتي مول',
                          style: pw.TextStyle(
                              fontSize: 18,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white)),
                      pw.SizedBox(height: 4),
                      pw.Text(
                          'وقت البدء: $startDate  |  وقت التقرير: $dateStr${label.isNotEmpty ? '  |  $label' : ''}',
                          style: const pw.TextStyle(
                              fontSize: 10, color: PdfColors.white)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.blue700),
                    borderRadius: pw.BorderRadius.circular(8),
                    color: PdfColors.blue50,
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text('إجمالي الدولار (\$)',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 12)),
                      pw.SizedBox(height: 6),
                      pw.Text('\$${widget.session['totalUsd']}',
                          style: pw.TextStyle(
                              fontSize: 20,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900)),
                      pw.Text('عدد العمليات: ${widget.session['countUsd']}',
                          style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.green700),
                    borderRadius: pw.BorderRadius.circular(8),
                    color: PdfColors.green50,
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text('إجمالي السوري (ل.س)',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 12)),
                      pw.SizedBox(height: 6),
                      pw.Text('${widget.session['totalSyp']} ل.س',
                          style: pw.TextStyle(
                              fontSize: 20,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.green900)),
                      pw.Text('عدد العمليات: ${widget.session['countSyp']}',
                          style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Text(
              'إجمالي العمليات خلال الجلسة: ${receipts.length} عملية | عدد الصور المرفقة: ${images.length}',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 14),
          if (sypReceipts.isNotEmpty) ...[
            pw.Text('جدول عمليات الليرة السورية (ل.س)',
                style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.green900)),
            pw.SizedBox(height: 6),
            buildTable(sypReceipts, 'SYP'),
            pw.SizedBox(height: 16),
          ],
          if (usdReceipts.isNotEmpty) ...[
            pw.Text('جدول عمليات الدولار (\$)',
                style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue900)),
            pw.SizedBox(height: 6),
            buildTable(usdReceipts, 'USD'),
            pw.SizedBox(height: 16),
          ],
          if (images.isNotEmpty) ...[
            pw.NewPage(),
            pw.Text('صور الإشعارات المرفقة',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('صور السوري (${sypReceipts.length})',
                          style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.green900)),
                      pw.SizedBox(height: 6),
                      pw.GridView(
                        crossAxisCount: 2,
                        childAspectRatio: 1,
                        children: sypReceipts.map((r) {
                          final img = imagesCache[r.imagePath];
                          if (img == null) return pw.SizedBox();
                          return pw.Padding(
                            padding: const pw.EdgeInsets.all(3),
                            child: pw.Image(img, fit: pw.BoxFit.cover),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('صور الدولار (${usdReceipts.length})',
                          style: pw.TextStyle(
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900)),
                      pw.SizedBox(height: 6),
                      pw.GridView(
                        crossAxisCount: 2,
                        childAspectRatio: 1,
                        children: usdReceipts.map((r) {
                          final img = imagesCache[r.imagePath];
                          if (img == null) return pw.SizedBox();
                          return pw.Padding(
                            padding: const pw.EdgeInsets.all(3),
                            child: pw.Image(img, fit: pw.BoxFit.cover),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          pw.SizedBox(height: 20),
          pw.Center(
            child: pw.Text('سيتي مول - تقرير آلي',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
          ),
        ],
      ),
    );
    return doc;
  }

  pw.Widget _cell(String text, {bool header = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(4),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: header ? 9 : 8,
          fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: header ? PdfColors.white : PdfColors.black,
        ),
        textAlign: pw.TextAlign.center,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(widget.session['date']);
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(date);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1565C0),
        title: const Text('تفاصيل الجلسة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: _generating
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.share, color: Colors.white),
            onPressed: _generating ? null : _exportAndSharePdf,
            tooltip: 'تصدير ومشاركة PDF',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildReportCard(dateStr),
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
                            MaterialPageRoute(builder: (_) => _FullImageScreen(image: images[i], index: i + 1)),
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
                                      decoration: BoxDecoration(color: Colors.black.withOpacity(0.6), borderRadius: BorderRadius.circular(8)),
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

  Widget _buildReportCard(String dateStr) {
    final label = (widget.session['label'] ?? '') as String;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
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
                Text(label.isEmpty ? dateStr : '$label - $dateStr',
                    style: const TextStyle(color: Colors.white70, fontSize: 14)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _reportRow('عدد إشعارات السوري', '${widget.session['countSyp']}', const Color(0xFF1565C0)),
                _reportDivider(),
                _reportRow('مجموع السوري', '${widget.session['totalSyp']} ل.س', const Color(0xFF1565C0)),
                _reportDivider(),
                _reportRow('عدد إشعارات الدولار', '${widget.session['countUsd']}', const Color(0xFFD32F2F)),
                _reportDivider(),
                _reportRow('مجموع الدولار', '${widget.session['totalUsd']} \$', const Color(0xFFD32F2F)),
                _reportDivider(),
                _reportRow('عدد الصور الكلي', '${widget.session['totalImages']}', const Color(0xFF2E7D32)),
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

// ==================== عرض الصورة الكاملة ====================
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
