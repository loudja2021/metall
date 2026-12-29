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
      title: 'كشف المعادن',
      debugShowCheckedModeBanner: false,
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
  late AudioPlayer _player;
  Timer? _beepTimer;

  double _x = 0.0;
  double _y = 0.0;
  double _z = 0.0;
  double _field = 0.0;
  int _count = 0;
  String? _error;

  double _bx = 0.0;
  double _by = 0.0;
  double _bz = 0.0;
  double _deviation = 0.0;
  bool _calibrated = false;

  double _threshold = 1.5;
  bool _isCalibratingManual = false;
  String _calibrationStatus = 'لم تتم المعايرة';

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _startListening();
  }

  void _startListening() {
    _sub = magnetometerEventStream(samplingPeriod: SensorInterval.normalInterval).listen((event) {
      if (!mounted) return;
      setState(() {
        _x = _x + 0.2 * (event.x - _x);
        _y = _y + 0.2 * (event.y - _y);
        _z = _z + 0.2 * (event.z - _z);
        _field = sqrt(_x * _x + _y * _y + _z * _z);
        _count++;
        _updateDeviation();
      });
    }, onError: (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); });
    });
  }

  void _updateDeviation() {
    _deviation = sqrt(pow(_x - _bx, 2) + pow(_y - _by, 2) + pow(_z - _bz, 2));
    if (_calibrated && _deviation < (_threshold * 2)) {
      _bx = _bx + 0.005 * (_x - _bx);
      _by = _by + 0.005 * (_y - _by);
      _bz = _bz + 0.005 * (_z - _bz);
    }
    _manageBeep();
  }

  void _manageBeep() {
    if (_calibrated && _deviation > _threshold) {
      if (_beepTimer == null || !_beepTimer!.isActive) {
        int interval = (600 - (_deviation * 20)).clamp(120, 600).toInt();
        _beepTimer = Timer(Duration(milliseconds: interval), () {
          if (!mounted) return;
          _player.play(BytesSource(_makeBeep()));
          _beepTimer = null;
          _manageBeep();
        });
      }
    } else {
      _beepTimer?.cancel();
      _beepTimer = null;
    }
  }

  void _startManualCalibration() {
    setState(() {
      _isCalibratingManual = true;
      _calibrationStatus = 'جاري المعايرة';
    });

    List<double> sumX = [];
    List<double> sumY = [];
    List<double> sumZ = [];

    Timer.periodic(const Duration(milliseconds: 100), (timer) {
      sumX.add(_x);
      sumY.add(_y);
      sumZ.add(_z);

      if (sumX.length >= 20) {
        timer.cancel();
        setState(() {
          _bx = sumX.reduce((a, b) => a + b) / sumX.length;
          _by = sumY.reduce((a, b) => a + b) / sumY.length;
          _bz = sumZ.reduce((a, b) => a + b) / sumZ.length;
          _calibrated = true;
          _isCalibratingManual = false;
          _calibrationStatus = 'تمت المعايرة';
        });
      }
    });
  }

  Uint8List _makeBeep() {
    const int sampleRate = 44100;
    const double frequency = 880.0;
    const double duration = 0.12;
    const int numSamples = (sampleRate * duration).toInt();
    const int bytesPerSample = 2;
    const int dataSize = numSamples * bytesPerSample;
    const int fileSize = 44 + dataSize;

    var buffer = ByteData(fileSize);
    var bytes = buffer.buffer.asUint8List();

    // RIFF header
    bytes.setRange(0, 4, 'RIFF'.codeUnits);
    buffer.setInt32(4, fileSize - 8, Endian.little);
    bytes.setRange(8, 12, 'WAVE'.codeUnits);

    // fmt sub-chunk
    bytes.setRange(12, 16, 'fmt '.codeUnits);
    buffer.setInt32(16, 16, Endian.little); // Subchunk1Size
    buffer.setInt16(20, 1, Endian.little);  // AudioFormat (PCM)
    buffer.setInt16(22, 1, Endian.little);  // NumChannels (1)
    buffer.setInt32(24, sampleRate, Endian.little);
    buffer.setInt32(28, sampleRate * bytesPerSample, Endian.little);
    buffer.setInt16(32, bytesPerSample, Endian.little);
    buffer.setInt16(34, 16, Endian.little); // BitsPerSample

    // data sub-chunk
    bytes.setRange(36, 40, 'data'.codeUnits);
    buffer.setInt32(40, dataSize, Endian.little);

    // Audio samples
    for (int i = 0; i < numSamples; i++) {
      double t = i / sampleRate;
      double val = sin(2 * pi * frequency * t);
      int sample = (val * 32767).toInt();
      buffer.setInt16(44 + (i * 2), sample, Endian.little);
    }

    return bytes;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _beepTimer?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isMetalDetected = _calibrated && _deviation > _threshold;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('كشف المعادن الفائق'),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                Text('خطأ: $_error', style: const TextStyle(color: Colors.red)),
              Card(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Text('قوة المجال المغناطيسي', style: TextStyle(fontSize: 16)),
                      const SizedBox(height: 8),
                      Text(
                        '${_field.toStringAsFixed(1)} µT',
                        style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text('X: ${_x.toStringAsFixed(2)}'),
                  Text('Y: ${_y.toStringAsFixed(2)}'),
                  Text('Z: ${_z.toStringAsFixed(2)}'),
                ],
              ),
              const SizedBox(height: 16),
              Text('الانحراف: ${_deviation.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (_deviation / 50).clamp(0.0, 1.0),
                minHeight: 10,
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isMetalDetected ? Colors.red.withOpacity(0.2) : Colors.green.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isMetalDetected ? 'تم رصد معدن' : 'لا يوجد معدن قريب',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: isMetalDetected ? Colors.red : Colors.green,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text('العتبة: ${_threshold.toStringAsFixed(1)}'),
              Slider(
                value: _threshold,
                min: 0.5,
                max: 20.0,
                divisions: 39,
                label: _threshold.toStringAsFixed(1),
                onChanged: (val) {
                  setState(() {
                    _threshold = val;
                  });
                },
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _isCalibratingManual ? null : () {
                  _startManualCalibration();
                },
                child: Text(_isCalibratingManual ? 'جاري المعايرة...' : 'معايرة يدوية'),
              ),
              const SizedBox(height: 8),
              Center(child: Text('حالة المعايرة: $_calibrationStatus')),
              const SizedBox(height: 16),
              Center(child: Text('عداد القراءات: $_count', style: const TextStyle(color: Colors.grey))),
            ],
          ),
        ),
      ),
    );
  }
}