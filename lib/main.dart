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
        primarySwatch: Colors.blue,
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.lightGreen),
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
        title: const Text('FlutterRow'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.rowing,
                    size: 60,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'FlutterRow',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Rowing Tracker',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer.withOpacity(0.8),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.bluetooth),
              title: const Text('Found Devices'),
              subtitle: Text('${foundDevices.length} device(s)'),
              onTap: () {
                Navigator.pop(context);
                _showFoundDevicesDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Workout History'),
              subtitle: const Text('Coming soon'),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Workout history coming soon!')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Settings'),
              subtitle: const Text('Coming soon'),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Settings coming soon!')),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.info),
              title: const Text('About'),
              onTap: () {
                Navigator.pop(context);
                showAboutDialog(
                  context: context,
                  applicationName: 'FlutterRow',
                  applicationVersion: '1.0.0',
                  children: [
                    const Text('Flutter App for Rowing machines like the Skandika Sryke 2 / Pro over BLE'),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Status Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isConnected
                    ? Colors.green.withOpacity(0.1)
                    : isScanning
                    ? Colors.orange.withOpacity(0.1)
                    : Colors.grey.withOpacity(0.1),
                border: Border(
                  bottom: BorderSide(
                    color: isConnected
                        ? Colors.green.withOpacity(0.3)
                        : isScanning
                        ? Colors.orange.withOpacity(0.3)
                        : Colors.grey.withOpacity(0.3),
                    width: 2,
                  ),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    isConnected
                        ? Icons.bluetooth_connected
                        : isScanning
                        ? Icons.bluetooth_searching
                        : Icons.bluetooth_disabled,
                    size: 32,
                    color: isConnected
                        ? Colors.green
                        : isScanning
                        ? Colors.orange
                        : Colors.grey,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    statusMessage,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isConnected
                          ? Colors.green[800]
                          : isScanning
                          ? Colors.orange[800]
                          : Colors.grey[800],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (isScanning) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),

            // Main Content Area
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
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
                      const SizedBox(height: 100),
                      const CircularProgressIndicator(),
                      const SizedBox(height: 20),
                      const Text('Waiting for data...'),
                    ] else if (!isScanning && foundDevices.isEmpty) ...[
                      const SizedBox(height: 100),
                      Icon(
                        Icons.bluetooth_disabled,
                        size: 80,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'No rowing machine connected',
                        style: TextStyle(
                          fontSize: 18,
                          color: Colors.grey[600],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Press Scan to search for your device',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Bottom Control Buttons - Fixed at bottom
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 4,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: isScanning || isConnected ? null : startScan,
                      icon: const Icon(Icons.bluetooth_searching),
                      label: Text(isScanning ? 'Scanning...' : 'Scan'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: isConnected ? disconnect : null,
                      icon: const Icon(Icons.bluetooth_disabled),
                      label: const Text('Disconnect'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFoundDevicesDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Found Devices'),
          content: foundDevices.isEmpty
              ? const Text('No devices found. Try scanning again.')
              : SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: foundDevices.length,
              itemBuilder: (context, index) {
                final device = foundDevices[index];
                return ListTile(
                  title: Text(device.advName.isEmpty ? 'Unknown Device' : device.advName),
                  subtitle: Text(device.remoteId.toString()),
                  trailing: TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      connectToDevice(device);
                    },
                    child: const Text('Connect'),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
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
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                size: 24,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    textBaseline: TextBaseline.alphabetic,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    children: [
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (unit.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Text(
                          unit,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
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