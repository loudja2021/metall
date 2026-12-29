import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vibration/vibration.dart';

void main() {
  runApp(const MetalDetectorApp());
}

class MetalDetectorApp extends StatelessWidget {
  const MetalDetectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'كشف المعادن',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.amber,
        brightness: Brightness.dark,
      ),
      home: const DetectorScreen(),
    );
  }
}

class DetectorScreen extends StatefulWidget {
  const DetectorScreen({super.key});

  @override
  State<DetectorScreen> createState() => _DetectorScreenState();
}

class _DetectorScreenState extends State<DetectorScreen> {
  double _currentStrength = 0.0;
  double _baseline = 0.0;
  double _threshold = 20.0;
  final List<double> _history = List.filled(60, 0.0);
  StreamSubscription<MagnetometerEvent>? _streamSubscription;
  DateTime _lastVibration = DateTime.now();

  @override
  void initState() {
    super.initState();
    _initSensor();
  }

  void _initSensor() {
    _streamSubscription = magnetometerEventStream().listen((event) {
      final double rawStrength = sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      final double adjusted = (rawStrength - _baseline).abs();

      setState(() {
        _currentStrength = adjusted;
        _history.removeAt(0);
        _history.add(_currentStrength);
      });

      if (_currentStrength > _threshold) {
        final now = DateTime.now();
        if (now.difference(_lastVibration).inMilliseconds > 500) {
          _lastVibration = now;
          Vibration.hasVibrator().then((hasVibrator) {
            if (hasVibrator == true) {
              Vibration.vibrate(duration: 100);
            }
          });
        }
      }
    });
  }

  void _calibrate() {
    setState(() {
      _baseline = sqrt(
        _history.isNotEmpty ? _history.last + _baseline : 0.0,
      );
      // ضبط بسيط للصفر المؤقت
      _baseline = _currentStrength + _baseline;
    });
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('كشف المعادن'),
          centerTitle: true,
        ),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // الشدة الحالية
              Column(
                children: [
                  const Text(
                    'شدة المجال المغناطيسي',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_currentStrength.toStringAsFixed(1)} ميكروتسلا',
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                    ),
                  ),
                ],
              ),

              // شريط الشدة
              LinearProgressIndicator(
                value: (_currentStrength / 100.0).clamp(0.0, 1.0),
                minHeight: 12,
                backgroundColor: Colors.grey[800],
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
              ),

              // الرسم البياني المبسط
              Container(
                height: 120,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[800]!),
                ),
                child: CustomPaint(
                  size: const Size(double.infinity, 100),
                  painter: ChartPainter(_history),
                ),
              ),

              // التحكم بالعتبة
              Column(
                children: [
                  Text(
                    'العتبة: ${_threshold.toStringAsFixed(1)}',
                    style: const TextStyle(fontSize: 16),
                  ),
                  Slider(
                    value: _threshold,
                    min: 5.0,
                    max: 60.0,
                    divisions: 55,
                    label: _threshold.toStringAsFixed(1),
                    onChanged: (value) {
                      setState(() {
                        _threshold = value;
                      });
                    },
                  ),
                ],
              ),

              // زر المعايرة
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    _calibrate();
                  },
                  child: const Text(
                    'معايرة',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChartPainter extends CustomPainter {
  final List<double> data;

  ChartPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.amber
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final path = Path();
    if (data.isEmpty) return;

    final double widthStep = size.width / (data.length - 1);
    final double maxHeight = 60.0;

    for (int i = 0; i < data.length; i++) {
      final double x = i * widthStep;
      final double normalizedY = (data[i] / maxHeight).clamp(0.0, 1.0);
      final double y = size.height - (normalizedY * size.height);

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return true;
  }
}