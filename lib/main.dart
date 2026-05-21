import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:permission_handler/permission_handler.dart';

// ─────────────────────────────────────────────
//  CONSTANTS
// ─────────────────────────────────────────────
const int kSampleRate = 300;
const int kDisplaySeconds = 5;
const int kMaxPoints = kSampleRate * kDisplaySeconds; // 1500 pts
const double kAdcMax = 4095.0;
const double kVrefMv = 3300.0;
const int kFilterSize = 9; // moving average window — try 5, 9, 11, 15

double adcToMv(double raw) => (raw / kAdcMax) * kVrefMv;

// ─────────────────────────────────────────────
//  MAIN
// ─────────────────────────────────────────────
void main() => runApp(const ECGApp());

class ECGApp extends StatelessWidget {
  const ECGApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ECG Monitor',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      home: const DeviceListPage(),
    );
  }

  ThemeData _buildTheme() {
    return ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xFF080C18),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF00E676),
        secondary: Color(0xFF00B0FF),
        surface: Color(0xFF0F1528),
        error: Color(0xFFFF5252),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF0F1528),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF080C18),
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: 'monospace',
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: Color(0xFF00E676),
          letterSpacing: 2,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  PAGE: DEVICE LIST
// ─────────────────────────────────────────────
class DeviceListPage extends StatefulWidget {
  const DeviceListPage({super.key});
  @override
  State<DeviceListPage> createState() => _DeviceListPageState();
}

class _DeviceListPageState extends State<DeviceListPage> {
  List<BluetoothDevice> _devices = [];
  bool _scanning = false;
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    _requestPermissionsAndLoad();
  }

  Future<void> _requestPermissionsAndLoad() async {
    await [
      Permission.bluetooth,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.location,
    ].request();
    _loadBondedDevices();
  }

  Future<void> _loadBondedDevices() async {
    setState(() => _scanning = true);
    try {
      final bonded = await FlutterBluetoothSerial.instance.getBondedDevices();
      setState(() => _devices = bonded);
    } catch (e) {
      _showSnack('Error retrieving devices: $e');
    } finally {
      setState(() => _scanning = false);
    }
  }

  Future<void> _connectTo(BluetoothDevice device) async {
    setState(() => _connecting = true);
    try {
      final conn = await BluetoothConnection.toAddress(device.address);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ECGMonitorPage(
            connection: conn,
            deviceName: device.name ?? device.address,
          ),
        ),
      );
    } catch (e) {
      _showSnack('Could not connect: $e');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: const Color(0xFF1A2340)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ECG  MONITOR')),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(Icons.favorite, color: Color(0xFF00E676), size: 48),
                const SizedBox(height: 8),
                Text(
                  'Select your ESP32',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
                    fontSize: 14,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF00B0FF).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border:
                  Border.all(color: const Color(0xFF00B0FF).withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline,
                    color: Color(0xFF00B0FF), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pair "ECG_ESP32_BT" first in Settings → Bluetooth',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _scanning || _connecting
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                            color: Color(0xFF00E676)),
                        const SizedBox(height: 12),
                        Text(
                          _connecting ? 'Connecting...' : 'Scanning...',
                          style: const TextStyle(color: Color(0xFF00E676)),
                        ),
                      ],
                    ),
                  )
                : _devices.isEmpty
                    ? Center(
                        child: Text(
                          'No paired devices found',
                          style:
                              TextStyle(color: Colors.white.withOpacity(0.4)),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _devices.length,
                        itemBuilder: (_, i) => _DeviceTile(
                          device: _devices[i],
                          onTap: () => _connectTo(_devices[i]),
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanning ? null : _loadBondedDevices,
        backgroundColor: const Color(0xFF00E676),
        foregroundColor: Colors.black,
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  final BluetoothDevice device;
  final VoidCallback onTap;
  const _DeviceTile({required this.device, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isESP = (device.name ?? '').contains('ECG');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isESP
              ? const Color(0xFF00E676).withOpacity(0.15)
              : Colors.white.withOpacity(0.05),
          child: Icon(
            Icons.bluetooth,
            color: isESP ? const Color(0xFF00E676) : Colors.white38,
          ),
        ),
        title: Text(
          device.name ?? 'Unknown device',
          style: TextStyle(
            color: isESP ? const Color(0xFF00E676) : Colors.white,
            fontWeight: isESP ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Text(
          device.address,
          style: const TextStyle(color: Colors.white38, fontSize: 11),
        ),
        trailing: const Icon(Icons.chevron_right, color: Colors.white24),
        onTap: onTap,
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  PAGE: ECG MONITOR
// ─────────────────────────────────────────────
class ECGMonitorPage extends StatefulWidget {
  final BluetoothConnection connection;
  final String deviceName;
  const ECGMonitorPage({
    super.key,
    required this.connection,
    required this.deviceName,
  });
  @override
  State<ECGMonitorPage> createState() => _ECGMonitorPageState();
}

class _ECGMonitorPageState extends State<ECGMonitorPage> {
  // ── Circular ECG display buffer (mV, filtered) ──
  final List<double> _ecgBuffer = List.filled(kMaxPoints, 1650.0);
  int _bufferHead = 0;
  int _sampleCount = 0;

  // ── Moving average filter buffer ──
  // Lives right here, next to the ECG buffer it feeds into.
  // Increase kFilterSize (top of file) to smooth more.
  final List<double> _filterBuf = List.filled(kFilterSize, 1650.0);
  int _filterIdx = 0;

  // ── AI diagnosis ──
  String _diagClass = '--';
  double _diagConf = 0.0;
  String _diagLabel = 'Waiting for data...';
  Color _diagColor = Colors.white38;

  // ── Statistics ──
  double _currentMv = 0.0;
  double _minMv = 9999.0;
  double _maxMv = 0.0;

  // ── Bluetooth ──
  String _btBuffer = '';
  bool _connected = true;

  // ── Chart ──
  double _yMin = 0.0;
  double _yMax = 3300.0;
  bool _autoScale = true;

  StreamSubscription<Uint8List>? _btSub;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  void _startListening() {
    _btSub = widget.connection.input!.listen(
      _onDataReceived,
      onDone: () {
        if (mounted) setState(() => _connected = false);
      },
      onError: (_) {
        if (mounted) setState(() => _connected = false);
      },
    );
  }

  void _onDataReceived(Uint8List data) {
    _btBuffer += utf8.decode(data, allowMalformed: true);
    final lines = _btBuffer.split('\n');
    _btBuffer = lines.removeLast();

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('E,')) {
        _parseECG(trimmed);
      } else if (trimmed.startsWith('DIAG,')) {
        _parseDiag(trimmed);
      }
    }
  }

  // ─────────────────────────────────────────
  //  ECG PARSING  +  MOVING AVERAGE FILTER
  // ─────────────────────────────────────────
  void _parseECG(String line) {
    // Format: "E,2048"
    final parts = line.split(',');
    if (parts.length < 2) return;
    final raw = double.tryParse(parts[1]);
    if (raw == null) return;

    // Step 1 — ADC raw count → millivolts
    final mv = adcToMv(raw.clamp(0, 4095));

    // Step 2 — Moving average filter
    //   Write the new mV sample into the circular filter buffer,
    //   then average all kFilterSize values.
    //   Result: high-frequency noise is suppressed while the
    //   slower QRS complex shape is preserved.
    _filterBuf[_filterIdx % kFilterSize] = mv;
    _filterIdx++;
    final smoothed =
        _filterBuf.reduce((a, b) => a + b) / kFilterSize.toDouble();

    // Step 3 — Store smoothed value in the display buffer
    _ecgBuffer[_bufferHead] = smoothed;
    _bufferHead = (_bufferHead + 1) % kMaxPoints;
    _sampleCount++;

    // Step 4 — Update statistics
    _currentMv = smoothed;
    if (smoothed < _minMv) _minMv = smoothed;
    if (smoothed > _maxMv) _maxMv = smoothed;

    // Step 5 — Auto-scale every 300 samples (once per second)
    if (_autoScale && _sampleCount % 300 == 0) {
      final range = _maxMv - _minMv;
      final padding = range * 0.2;
      _yMin = (_minMv - padding).clamp(0.0, 3300.0);
      _yMax = (_maxMv + padding).clamp(0.0, 3300.0);
    }

    if (mounted) setState(() {});
  }

  void _parseDiag(String line) {
    // Format: "DIAG,N,0.89"
    final parts = line.split(',');
    if (parts.length < 3) return;
    final cls = parts[1].trim();
    final conf = double.tryParse(parts[2].trim()) ?? 0.0;

    setState(() {
      _diagClass = cls;
      _diagConf = conf;
      switch (cls) {
        case 'N':
          _diagLabel = 'NORMAL SINUS RHYTHM';
          _diagColor = const Color(0xFF00E676);
          break;
        case 'A':
          _diagLabel = 'ATRIAL FIBRILLATION';
          _diagColor = const Color(0xFFFF9800);
          break;
        case 'O':
          _diagLabel = 'OTHER ARRHYTHMIA';
          _diagColor = const Color(0xFFFF5252);
          break;
        case '~':
          _diagLabel = 'NOISY SIGNAL';
          _diagColor = const Color(0xFF9E9E9E);
          break;
        default:
          _diagLabel = 'ANALYZING...';
          _diagColor = Colors.white38;
      }
    });
  }

  List<FlSpot> _buildSpots() {
    final spots = <FlSpot>[];
    for (int i = 0; i < kMaxPoints; i++) {
      final idx = (_bufferHead + i) % kMaxPoints;
      final t = i / kSampleRate.toDouble();
      spots.add(FlSpot(t, _ecgBuffer[idx]));
    }
    return spots;
  }

  void _disconnect() {
    widget.connection.close();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const DeviceListPage()),
    );
  }

  @override
  void dispose() {
    _btSub?.cancel();
    widget.connection.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deviceName.toUpperCase()),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Color(0xFF00E676)),
          onPressed: _disconnect,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 500),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _connected
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFF5252),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _connected ? 'LIVE' : 'DISCONNECTED',
                    style: TextStyle(
                      fontSize: 11,
                      color: _connected
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFF5252),
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _DiagCard(
            cls: _diagClass,
            label: _diagLabel,
            conf: _diagConf,
            color: _diagColor,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _StatChip(
                  label: 'CURRENT',
                  value: '${_currentMv.toStringAsFixed(0)} mV',
                  color: const Color(0xFF00B0FF),
                ),
                const SizedBox(width: 8),
                _StatChip(
                  label: 'MIN',
                  value: _minMv < 9999
                      ? '${_minMv.toStringAsFixed(0)} mV'
                      : '-- mV',
                  color: const Color(0xFF00E676),
                ),
                const SizedBox(width: 8),
                _StatChip(
                  label: 'MAX',
                  value:
                      _maxMv > 0 ? '${_maxMv.toStringAsFixed(0)} mV' : '-- mV',
                  color: const Color(0xFFFF5252),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() => _autoScale = !_autoScale),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _autoScale
                          ? const Color(0xFF00E676).withOpacity(0.15)
                          : Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _autoScale
                            ? const Color(0xFF00E676).withOpacity(0.4)
                            : Colors.white12,
                      ),
                    ),
                    child: Text(
                      'AUTO',
                      style: TextStyle(
                        fontSize: 10,
                        color: _autoScale
                            ? const Color(0xFF00E676)
                            : Colors.white38,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0A1020),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF00E676).withOpacity(0.15),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 4),
                    child: Text(
                      'mV',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.3),
                        fontSize: 11,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  Expanded(
                    child: LineChart(
                      _buildChartData(),
                      duration: Duration.zero,
                    ),
                  ),
                  Center(
                    child: Text(
                      'time (s)  —  ${kDisplaySeconds}s window',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.3),
                        fontSize: 11,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  LineChartData _buildChartData() {
    final yMin = _autoScale ? _yMin : 0.0;
    final yMax = _autoScale ? _yMax : 3300.0;
    final yRange = (yMax - yMin).clamp(100.0, 3300.0);

    return LineChartData(
      minX: 0,
      maxX: kDisplaySeconds.toDouble(),
      minY: yMin,
      maxY: yMax,
      clipData: const FlClipData.all(),
      gridData: FlGridData(
        show: true,
        drawVerticalLine: true,
        drawHorizontalLine: true,
        horizontalInterval: yRange / 4,
        verticalInterval: 1.0,
        getDrawingHorizontalLine: (_) => FlLine(
          color: Colors.white.withOpacity(0.06),
          strokeWidth: 1,
        ),
        getDrawingVerticalLine: (_) => FlLine(
          color: Colors.white.withOpacity(0.06),
          strokeWidth: 1,
        ),
      ),
      borderData: FlBorderData(
        show: true,
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      titlesData: FlTitlesData(
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 46,
            interval: yRange / 4,
            getTitlesWidget: (v, _) => Text(
              v.toStringAsFixed(0),
              style: TextStyle(
                color: Colors.white.withOpacity(0.35),
                fontSize: 10,
              ),
            ),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 1.0,
            getTitlesWidget: (v, _) => Text(
              '${v.toInt()}s',
              style: TextStyle(
                color: Colors.white.withOpacity(0.35),
                fontSize: 10,
              ),
            ),
          ),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: _buildSpots(),
          isCurved: false,
          color: const Color(0xFF00E676),
          barWidth: 1.5,
          isStrokeCapRound: true,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [
                const Color(0xFF00E676).withOpacity(0.08),
                const Color(0xFF00E676).withOpacity(0.0),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
//  HELPER WIDGETS
// ─────────────────────────────────────────────
class _DiagCard extends StatelessWidget {
  final String cls;
  final String label;
  final double conf;
  final Color color;
  const _DiagCard({
    required this.cls,
    required this.label,
    required this.conf,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withOpacity(0.15),
              border: Border.all(color: color.withOpacity(0.5), width: 2),
            ),
            child: Center(
              child: Text(
                cls,
                style: TextStyle(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AI DIAGNOSIS',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 10,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${(conf * 100).toStringAsFixed(1)}%',
                style: TextStyle(
                  color: color,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: 80,
                child: LinearProgressIndicator(
                  value: conf.clamp(0.0, 1.0),
                  backgroundColor: Colors.white.withOpacity(0.1),
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                  minHeight: 5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: color.withOpacity(0.6),
              fontSize: 9,
              letterSpacing: 1.5,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
