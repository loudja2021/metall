import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  runApp(const MetalDetectorApp());
}

class MetalDetectorApp extends StatelessWidget {
  const MetalDetectorApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'كشف المعادن',
      theme: ThemeData.dark(useMaterial3: true),
      home: const MetalDetectorScreen(),
    );
  }
}

class MetalDetectorScreen extends StatefulWidget {
  const MetalDetectorScreen({Key? key}) : super(key: key);

  @override
  State<MetalDetectorScreen> createState() => _MetalDetectorScreenState();
}

class _MetalDetectorScreenState extends State<MetalDetectorScreen> {
  StreamSubscription<MagnetometerEvent>? _sub;
  Timer? _alertTimer;

  double _x = 0.0;
  double _y = 0.0;
  double _z = 0.0;
  double _field = 0.0;
  double _baseline = 0.0;
  int _count = 0;
  String _error = '';
  double _threshold = 10.0;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  void _startListening() {
    _sub = magnetometerEventStream(samplingPeriod: SensorInterval.normalInterval).listen((event) {
      if (!mounted) return;
      setState(() {
        _x = event.x;
        _y = event.y;
        _z = event.z;
        _field = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
        _count++;
      });
      _checkAlert();
    }, onError: (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); });
    });
  }

  void _checkAlert() {
    double deviation = (_field - _baseline).abs();
    if (deviation > _threshold) {
      if (_alertTimer == null || !_alertTimer!.isActive) {
        _alertTimer = Timer.periodic(const Duration(milliseconds: 400), (timer) {
          SystemSound.play(SystemSoundType.alert);
        });
      }
    } else {
      _alertTimer?.cancel();
      _alertTimer = null;
    }
  }

  @override
  void dispose() {
    _alertTimer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double deviation = (_field - _baseline).abs();
    double progress = (deviation / 100.0).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('كشف المعادن'),
        centerTitle: true,
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: Text(
                    _error,
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    children: [
                      const Text(
                        'شدة الحقل المغناطيسي',
                        style: TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${_field.toStringAsFixed(2)} µT',
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text('X: ${_x.toStringAsFixed(2)}'),
                  Text('Y: ${_y.toStringAsFixed(2)}'),
                  Text('Z: ${_z.toStringAsFixed(2)}'),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'عدد القراءات: $_count',
                style: const TextStyle(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Text(
                'الانحراف: ${deviation.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 20),
              Center(
                child: deviation > _threshold
                    ? const Text(
                        'تم رصد معدن',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : const Text(
                        'لا يوجد معدن قريب',
                        style: TextStyle(
                          color: Colors.green,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _baseline = _field;
                  });
                },
                child: const Text('معايرة'),
              ),
              const SizedBox(height: 20),
              const Text('العتبة', style: TextStyle(fontSize: 16)),
              Slider(
                value: _threshold,
                min: 3.0,
                max: 60.0,
                divisions: 57,
                label: _threshold.toStringAsFixed(1),
                onChanged: (value) {
                  setState(() {
                    _threshold = value;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}