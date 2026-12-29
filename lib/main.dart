import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:audioplayers/audioplayers.dart';

void main() {
  runApp(const MetalDetectorApp());
}

class MetalDetectorApp extends StatelessWidget {
  const MetalDetectorApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'كاشف المعادن',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
        primaryColor: Colors.teal,
      ),
      home: const MetalDetectorHomePage(),
    );
  }
}

class MetalDetectorHomePage extends StatefulWidget {
  const MetalDetectorHomePage({Key? key}) : super(key: key);

  @override
  State<MetalDetectorHomePage> createState() => _MetalDetectorHomePageState();
}

class _MetalDetectorHomePageState extends State<MetalDetectorHomePage> {
  double _x = 0.0;
  double _y = 0.0;
  double _z = 0.0;

  double _bx = 0.0;
  double _by = 0.0;
  double _bz = 0.0;

  double _deviation = 0.0;
  double _threshold = 1.5;
  int _count = 0;

  bool _isCalibrating = false;
  String _calibrationStatus = 'جاهز';

  StreamSubscription<MagnetometerEvent>? _magnetometerSubscription;
  final AudioPlayer _audioPlayer = AudioPlayer();

  Timer? _beepTimer;
  int _lastBeepInterval = 600;

  @override
  void initState() {
    super.initState();
    _initSensor();
    _startBeepLoop();
  }

  void _initSensor() {
    try {
      _magnetometerSubscription = magnetometerEventStream(
        samplingPeriod: SensorInterval.normalInterval,
      ).listen(
        (MagnetometerEvent event) {
          setState(() {
            _x = (_x * 0.8) + (event.x * 0.2);
            _y = (_y * 0.8) + (event.y * 0.2);
            _z = (_z * 0.8) + (event.z * 0.2);
            _count++;

            _deviation = sqrt(
              pow(_x - _bx, 2) + pow(_y - _by, 2) + pow(_z - _bz, 2),
            );

            if (_deviation < (_threshold * 2)) {
              _bx = _bx + (_x - _bx) * 0.005;
              _by = _by + (_y - _by) * 0.005;
              _bz = _bz + (_z - _bz) * 0.005;
            }
          });
        },
        onError: (error) {
          setState(() {
            _calibrationStatus = 'خطأ في المستشعر: $error';
          });
        },
      );
    } catch (e) {
      setState(() {
        _calibrationStatus = 'تعذر تشغيل المستشعر: $e';
      });
    }
  }

  void _startCalibration() async {
    if (_isCalibrating) return;
    setState(() {
      _isCalibrating = true;
      _calibrationStatus = 'جاري المعايرة... يرجى الثبات';
    });

    List<double> tempX = [];
    List<double> tempY = [];
    List<double> tempZ = [];

    Timer.periodic(const Duration(milliseconds: 100), (timer) {
      tempX.add(_x);
      tempY.add(_y);
      tempZ.add(_z);

      if (tempX.length >= 20) {
        timer.cancel();
        double sumX = tempX.reduce((a, b) => a + b);
        double sumY = tempY.reduce((a, b) => a + b);
        double sumZ = tempZ.reduce((a, b) => a + b);

        setState(() {
          _bx = sumX / tempX.length;
          _by = sumY / tempY.length;
          _bz = sumZ / tempZ.length;
          _isCalibrating = false;
          _calibrationStatus = 'تمت المعايرة بنجاح';
        });
      }
    });
  }

  Future<void> _makeBeep() async {
    try {
      final double sampleRate = 44100.0;
      final double duration = 0.12;
      final int numSamples = (sampleRate * duration).toInt();
      final double frequency = 880.0;

      final int byteRate = (sampleRate * 2).toInt();
      final int dataSize = numSamples * 2;
      final int chunkSize = 36 + dataSize;

      var buffer = ByteData(44 + dataSize);

      buffer.setUint8(0, 0x52); // R
      buffer.setUint8(1, 0x49); // I
      buffer.setUint8(2, 0x46); // F
      buffer.setUint8(3, 0x46); // F
      buffer.setUint32(4, chunkSize, Endian.little);
      buffer.setUint8(8, 0x57);  // W
      buffer.setUint8(9, 0x41);  // A
      buffer.setUint8(10, 0x56); // V
      buffer.setUint8(11, 0x45); // E
      buffer.setUint8(12, 0x66); // f
      buffer.setUint8(13, 0x6D); // m
      buffer.setUint8(14, 0x74); // t
      buffer.setUint8(15, 0x20); // ' '
      buffer.setUint32(16, 16, Endian.little);
      buffer.setUint16(20, 1, Endian.little);
      buffer.setUint16(22, 1, Endian.little);
      buffer.setUint32(24, sampleRate.toInt(), Endian.little);
      buffer.setUint32(28, byteRate, Endian.little);
      buffer.setUint16(32, 2, Endian.little);
      buffer.setUint16(34, 16, Endian.little);
      buffer.setUint8(36, 0x64); // d
      buffer.setUint8(37, 0x61); // a
      buffer.setUint8(38, 0x74); // t
      buffer.setUint8(39, 0x61); // a
      buffer.setUint32(40, dataSize, Endian.little);

      int offset = 44;
      for (int i = 0; i < numSamples; i++) {
        double t = i / sampleRate;
        double value = sin(2 * pi * frequency * t);
        int sample = (value * 32767).toInt();
        buffer.setInt16(offset, sample, Endian.little);
        offset += 2;
      }

      Uint8List wavBytes = buffer.buffer.asUint8List();
      await _audioPlayer.play(BytesSource(wavBytes));
    } catch (_) {}
  }

  void _startBeepLoop() {
    _beepTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (_deviation > _threshold) {
        int currentInterval = (600 - (_deviation * 20)).clamp(120, 600).toInt();
        if ((_lastBeepInterval - currentInterval).abs() > 50 || currentInterval <= 150) {
          _makeBeep();
          _lastBeepInterval = currentInterval;
        }
      }
    });
  }

  @override
  void dispose() {
    _magnetometerSubscription?.cancel();
    _beepTimer?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double _field = sqrt(_x * _x + _y * _y + _z * _z);
    bool isMetalDetected = _deviation > _threshold;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('كاشف المعادن المتطور'),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                elevation: 4.0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Column(
                    children: [
                      const Text(
                        'شدة المجال المغناطيسي',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${_field.toStringAsFixed(2)} µT',
                        style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          color: Colors.tealAccent,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 20,
                        ),
                        decoration: BoxDecoration(
                          color: isMetalDetected
                              ? Colors.red.withOpacity(0.2)
                              : Colors.green.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isMetalDetected ? Colors.red : Colors.green,
                          ),
                        ),
                        child: Text(
                          isMetalDetected ? 'تم رصد معدن' : 'لا يوجد معدن قريب',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isMetalDetected ? Colors.red : Colors.green,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                elevation: 4.0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'البيانات التفصيلية',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Divider(),
                      const SizedBox(height: 8),
                      Text('الانحراف الحالي: ${_deviation.toStringAsFixed(2)}'),
                      const SizedBox(height: 6),
                      Text('المحور X: ${_x.toStringAsFixed(2)}'),
                      const SizedBox(height: 6),
                      Text('المحور Y: ${_y.toStringAsFixed(2)}'),
                      const SizedBox(height: 6),
                      Text('المحور Z: ${_z.toStringAsFixed(2)}'),
                      const SizedBox(height: 6),
                      Text('عداد القراءات: $_count'),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: (_deviation / (_threshold * 3)).clamp(0.0, 1.0),
                        backgroundColor: Colors.grey[800],
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isMetalDetected ? Colors.red : Colors.teal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                elevation: 4.0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'إعدادات العتبة والحساسية',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'قيمة العتبة: ${_threshold.toStringAsFixed(1)}',
                        style: const TextStyle(color: Colors.tealAccent),
                      ),
                      Slider(
                        value: _threshold,
                        min: 0.5,
                        max: 20.0,
                        divisions: 39,
                        label: _threshold.toStringAsFixed(1),
                        onChanged: (double value) {
                          setState(() {
                            _threshold = value;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                ),
                onPressed: () {
                  _startCalibration();
                },
                child: Text(
                  _isCalibrating ? 'جاري المعايرة...' : 'بدء المعايرة',
                  style: const TextStyle(fontSize: 16, color: Colors.white),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  _calibrationStatus,
                  style: const TextStyle(color: Colors.grey, fontSize: 14),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}