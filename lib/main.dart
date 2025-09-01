import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'rowing_data.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlutterRow',
      theme: ThemeData(
        primarySwatch: Colors.green,
        useMaterial3: true,
      ),
      home: const RowingTrackerScreen(),
    );
  }
}

class RowingTrackerScreen extends StatefulWidget {
  const RowingTrackerScreen({super.key});

  @override
  State<RowingTrackerScreen> createState() => _RowingTrackerScreenState();
}

class _RowingTrackerScreenState extends State<RowingTrackerScreen> {
  // BLE related variables
  BluetoothDevice? connectedDevice;
  StreamSubscription<List<int>>? dataSubscription;
  bool isScanning = false;
  bool isConnected = false;
  String statusMessage = 'Press Scan to find your rowing machine';
  List<BluetoothDevice> foundDevices = [];

  // Rowing data
  RowingData? currentData;

  // UUIDs from your log (using lowercase for consistency)
  final String fitnessMachineService = "00001826-0000-1000-8000-00805f9b34fb";
  final String rowerDataCharacteristic = "00002ad1-0000-1000-8000-00805f9b34fb";
  final String controlPointCharacteristic = "00002ad9-0000-1000-8000-00805f9b34fb";

  @override
  void initState() {
    super.initState();
    requestPermissions();
  }

  Future<void> requestPermissions() async {
    // Request necessary permissions
    await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();
  }

  Future<void> startScan() async {
    setState(() {
      isScanning = true;
      statusMessage = 'Scanning for devices...';
      foundDevices.clear();
    });

    // Start scanning for devices
    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));

    // Listen to scan results
    FlutterBluePlus.scanResults.listen((results) {
      for (ScanResult result in results) {
        // Debug: Show all found devices
        if (!foundDevices.contains(result.device)) {
          setState(() {
            foundDevices.add(result.device);
            statusMessage = 'Found ${foundDevices.length} device(s)...';
          });
        }

        // Look for your device - it might show as "FS-01A9EA" or similar
        if (result.device.advName.contains("FS-") ||
            result.advertisementData.advName.contains("FS-")) {
          if (kDebugMode) {
            print('Found rowing machine: ${result.device.advName}');
          }
          setState(() {
            statusMessage = 'Found rowing machine! Connecting...';
          });
          connectToDevice(result.device);
          FlutterBluePlus.stopScan();
          break;
        }
      }
    });

    // Stop scanning after timeout
    await Future.delayed(const Duration(seconds: 10));
    if (!isConnected) {
      setState(() {
        isScanning = false;
        statusMessage = foundDevices.isEmpty
            ? 'No devices found. Make sure Bluetooth is on and the rowing machine is powered on.'
            : 'Found ${foundDevices.length} device(s) but no rowing machine. Is it powered on?';
      });
    }
  }

  Future<void> connectToDevice(BluetoothDevice device) async {
    try {
      setState(() {
        statusMessage = 'Connecting to device...';
      });

      // Connect to the device
      await device.connect();
      setState(() {
        connectedDevice = device;
        isConnected = true;
        statusMessage = 'Connected! Discovering services...';
      });

      // Discover services
      List<BluetoothService> services = await device.discoverServices();

      // Find the Fitness Machine Service
      for (BluetoothService service in services) {
        if (service.uuid.toString().toLowerCase() == fitnessMachineService.toLowerCase()) {
          if (kDebugMode) {
            print('Found Fitness Machine Service');
          }
          setState(() {
            statusMessage = 'Setting up data stream...';
          });

          // Find the Rower Data characteristic
          for (BluetoothCharacteristic characteristic in service.characteristics) {
            if (characteristic.uuid.toString().toLowerCase() == rowerDataCharacteristic.toLowerCase()) {
              if (kDebugMode) {
                print('Found Rower Data Characteristic');
              }

              // Enable notifications
              await characteristic.setNotifyValue(true);

              // Listen to data
              dataSubscription = characteristic.lastValueStream.listen((value) {
                if (value.length >= 20) {
                  setState(() {
                    currentData = RowingData.fromBytes(value);
                    statusMessage = 'Receiving data from rowing machine';
                  });
                }
              });
            }

            // Also setup control point if needed
            if (characteristic.uuid.toString().toLowerCase() == controlPointCharacteristic.toLowerCase()) {
              if (kDebugMode) {
                print('Found Control Point Characteristic');
              }
              await characteristic.setNotifyValue(true);

              // Request control (from your logs)
              await characteristic.write([0x00], withoutResponse: false);
              await Future.delayed(const Duration(milliseconds: 200));

              // Start workout
              await characteristic.write([0x07], withoutResponse: false);
            }
          }
        }
      }

      setState(() {
        statusMessage = 'Connected and ready! Start rowing!';
      });
    } catch (e) {
      if (kDebugMode) {
        print('Connection error: $e');
      }
      setState(() {
        isConnected = false;
        statusMessage = 'Connection failed: ${e.toString()}';
      });
    }
  }

  Future<void> disconnect() async {
    await dataSubscription?.cancel();
    await connectedDevice?.disconnect();
    setState(() {
      connectedDevice = null;
      isConnected = false;
      currentData = null;
      statusMessage = 'Disconnected. Press Scan to reconnect.';
      foundDevices.clear();
    });
  }

  @override
  void dispose() {
    disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('FlutterRow'),
        backgroundColor: Colors.pink,
      ),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Connection status
              Container(
                padding: EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: isConnected ? Colors.green[100] : Colors.red[100],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isConnected ? 'Connected to Rowing Machine' : 'Not Connected',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isConnected ? Colors.green[800] : Colors.red[800],
                  ),
                ),
              ),

              SizedBox(height: 30),

              // Display rowing data
              if (currentData != null) ...[
                DataCard(
                  title: 'Stroke Rate',
                  value: currentData!.strokeRate.toStringAsFixed(1),
                  unit: 'strokes/min',
                  icon: Icons.rowing,
                ),
                DataCard(
                  title: 'Distance',
                  value: currentData!.totalDistance.toString(),
                  unit: 'm',
                  icon: Icons.straighten,
                ),
                DataCard(
                  title: 'Pace (500m)',
                  value: currentData!.formattedPace,
                  unit: '',
                  icon: Icons.speed,
                ),
                DataCard(
                  title: 'Power',
                  value: currentData!.instantaneousPower.toString(),
                  unit: 'W',
                  icon: Icons.bolt,
                ),
                DataCard(
                  title: 'Time',
                  value: currentData!.formattedElapsedTime,
                  unit: '',
                  icon: Icons.timer,
                ),
                DataCard(
                  title: 'Calories',
                  value: currentData!.totalEnergy.toString(),
                  unit: 'kcal',
                  icon: Icons.local_fire_department,
                ),
              ] else if (isConnected) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                const Text('Waiting for data...'),
              ],

              Spacer(),

              // Control buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton.icon(
                    onPressed: isScanning || isConnected ? null : startScan,
                    icon: const Icon(Icons.bluetooth_searching),
                    label: Text(isScanning ? 'Scanning...' : 'Scan'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: isConnected ? disconnect : null,
                    icon: const Icon(Icons.bluetooth_disabled),
                    label: const Text('Disconnect'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Widget for displaying data cards
class DataCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final IconData icon;

  const DataCard({
    super.key,
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Icon(icon, size: 30, color: Colors.blue),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                  Row(
                    textBaseline: TextBaseline.alphabetic,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    children: [
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        unit,
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}