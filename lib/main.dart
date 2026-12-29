import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vibration/vibration.dart';

void main() {
  runApp(
    MaterialApp(
      title: 'كاشف المعادن',
      theme: ThemeData.dark(),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: DetectorScreen(),
      ),
    ),
  );
}

class DetectorScreen extends StatefulWidget {
  const DetectorScreen({Key? key}) : super(key: key);

  @override
  State<DetectorScreen> createState() => _DetectorScreenState();
}

class _DetectorScreenState extends State<DetectorScreen> {
  // المتغيرات الأساسية
  StreamSubscription<MagnetometerEvent>? _magSubscription;
  final List<double> _readings = List.filled(60, 0.0, growable: false);
  double _currentMagnitude = 0.0;
  double? _baseline; // مرجع المعايرة
  double _threshold = 15.0; // العتبة الافتراضية
  Timer? _vibrationTimer;

  @override
  void initState() {
    super.initState();
    _magSubscription = magnetometerEvents.listen((MagnetometerEvent event) {
      final magnitude = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      setState(() {
        _currentMagnitude = magnitude;
        // تحديث قائمة آخر 60 قراءة
        _readings.removeAt(0);
        _readings.add(magnitude);
        _manageVibration();
      });
    });
  }

  // تشغيل/إيقاف الاهتزاز حسب الانحراف والعتبة
  void _manageVibration() {
    final deviation = _baseline == null ? 0.0 : (_currentMagnitude - _baseline!).abs();
    final shouldVibrate = deviation > _threshold;

    if (shouldVibrate && _vibrationTimer == null) {
      _vibrationTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
        Vibration.vibrate(duration: 60);
      });
    } else if (!shouldVibrate && _vibrationTimer != null) {
      _vibrationTimer?.cancel();
      _vibrationTimer = null;
    }
  }

  @override
  void dispose() {
    _magSubscription?.cancel();
    _vibrationTimer?.cancel();
    super.dispose();
  }

  // حساب الانحراف
  double get _deviation {
    if (_baseline == null) return 0.0;
    return (_currentMagnitude - _baseline!).abs();
  }

  // اختيار لون شريط التقدم حسب الشدة
  Color _progressColor(double deviation) {
    final ratio = (deviation / 100).clamp(0.0, 1.0);
    if (ratio < 0.33) return Colors.green;
    if (ratio < 0.66) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    final deviation = _deviation;
    final progressValue = (deviation / 100).clamp(0.0, 1.0);
    final isMetalDetected = deviation > _threshold;

    return Scaffold(
      appBar: AppBar(
        title: const Text('كاشف المعادن'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // عرض القوة الحالية
            Text(
              '${_currentMagnitude.toStringAsFixed(2)} µT',
              style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            // عرض الانحراف
            Text(
              'الانحراف: ${deviation.toStringAsFixed(2)} µT',
              style: const TextStyle(fontSize: 20),
            ),
            const SizedBox(height: 8),
            // شريط التقدم
            LinearProgressIndicator(
              value: progressValue,
              minHeight: 12,
              backgroundColor: Colors.grey[800],
              valueColor: AlwaysStoppedAnimation<Color>(_progressColor(deviation)),
            ),
            const SizedBox(height: 12),
            // نص حالة الكشف
            Text(
              isMetalDetected ? 'تم رصد معدن' : 'لا يوجد معدن قريب',
              style: TextStyle(
                fontSize: 24,
                color: isMetalDetected ? Colors.red : Colors.green,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            // زر المعايرة
            ElevatedButton(
              onPressed {
                setState(() {
                  _baseline = _currentMagnitude;
                });
              },
              child: const Text('معايرة'),
            ),
            const SizedBox(height: 12),
            // شريط التحكم بالحساسية
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الحساسية'),
                Slider(
                  min: 5,
                  max: 60,
                  divisions: 55,
                  value: _threshold,
                  label: _threshold.toStringAsFixed(0),
                  onChanged: (value) {
                    setState(() {
                      _threshold = value;
                      _manageVibration(); // تحديث حالة الاهتزاز فور تغيير العتبة
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            // رسم بياني للقراءات الأخيرة
            Expanded(
              child: CustomPaint(
                painter: _GraphPainter(_readings),
                child: const Center(),
              ),
            ),
            const SizedBox(height: 8),
            // تنبيه في الأسفل
            const Text(
              'يبعد الهاتف عن المغناطيس ومكبرات الصوت، ولا يكشف الذهب والنحاس',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

// رسام الرسم البياني البسيط
class _GraphPainter extends CustomPainter {
  final List<double> data;
  _GraphPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.cyanAccent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final maxVal = data.reduce(max);
    final minVal = data.reduce(min);
    final verticalScale = maxVal - minVal == 0 ? 1 : maxVal - minVal;

    final path = Path();
    for (int i = 0; i < data.length; i++) {
      final x = (i / (data.length - 1)) * size.width;
      final y = size.height - ((data[i] - minVal) / verticalScale) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) =>
      oldDelegate.data != data;
}