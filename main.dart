
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:fl_chart/fl_chart.dart';

import 'firebase_options.dart';

// =====================================
// FIREBASE CONFIGURATION
// =====================================

const String databaseUrl =
    'https://safe-sight-456c9-default-rtdb.firebaseio.com';

const String esp32Uid =
    'H5BbcHKKzFaVTCU21VJ7m4gYzBO2';

late DatabaseReference smartHomeRef;
late DatabaseReference esp32SensorRef;
late DatabaseReference deviceCommandsRef;

// =====================================
// MAIN FUNCTION
// =====================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  User? user = FirebaseAuth.instance.currentUser;

  if (user == null) {
    final credential =
        await FirebaseAuth.instance.signInAnonymously();
    user = credential.user!;
  }

  debugPrint('================================');
  debugPrint('FLUTTER FIREBASE UID: ${user.uid}');
  debugPrint('ESP32 FIREBASE UID: $esp32Uid');
  debugPrint('================================');

  final database = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: databaseUrl,
  );

  smartHomeRef = database.ref('smartHome/${user.uid}');

  esp32SensorRef =
      database.ref('esp32/$esp32Uid/sensors');

  deviceCommandsRef = database.ref('deviceCommands');

  final fanSnapshot =
      await deviceCommandsRef.child('fan').get();

  if (!fanSnapshot.exists) {
    await deviceCommandsRef.child('fan').set(false);
  }

  final lightSnapshot =
      await deviceCommandsRef.child('light').get();

  if (!lightSnapshot.exists) {
    await deviceCommandsRef.child('light').set(false);
  }

  runApp(const SmartHomeApp());
}

// =====================================
// SMART HOME APPLICATION
// =====================================

class SmartHomeApp extends StatelessWidget {
  const SmartHomeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Home IoT',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

// =====================================
// HOME PAGE
// =====================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;

  DateTime? selectedDate;

  StreamSubscription<DatabaseEvent>?
      sensorHistorySubscription;

  int? lastSavedTimestamp;

  // =====================================
  // INITIALIZATION
  // =====================================

  @override
  void initState() {
    super.initState();
    startSensorHistoryRecording();
  }

  // =====================================
  // SAVE ESP32 SENSOR DATA TO HISTORY
  // =====================================

  void startSensorHistoryRecording() {
    sensorHistorySubscription =
        esp32SensorRef.onValue.listen((event) async {
      try {
        final rawData = event.snapshot.value;

        if (rawData is! Map) return;

        final sensors =
            Map<String, dynamic>.from(rawData);

        final temperature =
            (sensors['temperature'] as num?)?.toDouble();

        final humidity =
            (sensors['humidity'] as num?)?.toDouble();

        final timestamp =
            (sensors['timestamp'] as num?)?.toInt();

        if (temperature == null ||
            humidity == null ||
            timestamp == null) {
          return;
        }

        if (timestamp == lastSavedTimestamp) return;

        lastSavedTimestamp = timestamp;

        await smartHomeRef.child('history').push().set({
          'temperature': temperature,
          'humidity': humidity,
          'timestamp': timestamp,
        });

        debugPrint(
          'ESP32 sensor reading saved to history',
        );
      } catch (e) {
        debugPrint('History recording error: $e');
      }
    });
  }

  // =====================================
  // DISPOSE
  // =====================================

  @override
  void dispose() {
    sensorHistorySubscription?.cancel();
    super.dispose();
  }

  // =====================================
  // UPDATE FAN AND LIGHT + SAVE ACTIVITY
  // =====================================

  Future<void> updateDevice(
      String device, bool value) async {
    debugPrint('SWITCH PRESSED: $device = $value');

    try {
      await deviceCommandsRef
          .child(device)
          .set(value);

      debugPrint('$device updated: $value');

      final activityRef =
          smartHomeRef.child('deviceActivity').push();

      await activityRef.set({
        'device': device == 'fan' ? 'Fan' : 'Light',
        'status': value ? 'ON' : 'OFF',
        'timestamp': ServerValue.timestamp,
      });

      debugPrint('$device activity saved successfully');
    } catch (e, stackTrace) {
      debugPrint('DEVICE UPDATE ERROR: $e');
      debugPrint('ERROR DETAILS: $stackTrace');
    }
  }

  // =====================================
  // MAIN BUILD AND NAVIGATION
  // =====================================

  @override
  Widget build(BuildContext context) {
    final pages = [
      buildHome(),
      buildDevices(),
      buildAnalytics(),
      buildActivity(),
      buildSettings(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Home IoT'),
        centerTitle: true,
      ),

      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),

      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,

        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },

        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),

          NavigationDestination(
            icon: Icon(Icons.devices),
            label: 'Devices',
          ),

          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            label: 'Analytics',
          ),

          NavigationDestination(
            icon: Icon(Icons.history),
            label: 'Activity',
          ),

          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  // =====================================
  // HOME SCREEN
  // =====================================

  Widget buildHome() {
    return StreamBuilder<DatabaseEvent>(
      stream: esp32SensorRef.onValue,

      builder: (context, sensorSnapshot) {
        if (sensorSnapshot.hasError) {
          return const Center(
            child: Text('Sensor database connection error'),
          );
        }

        if (!sensorSnapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final rawSensorData =
            sensorSnapshot.data!.snapshot.value;

        if (rawSensorData is! Map) {
          return const Center(
            child: Text(
              'Waiting for ESP32 sensor data.\n'
              'Start your Wokwi simulation.',
              textAlign: TextAlign.center,
            ),
          );
        }

        final sensors =
            Map<String, dynamic>.from(rawSensorData);

        final temperature =
            (sensors['temperature'] as num?)?.toDouble() ?? 0;

        final humidity =
            (sensors['humidity'] as num?)?.toDouble() ?? 0;

        return StreamBuilder<DatabaseEvent>(
          stream: deviceCommandsRef.onValue,

          builder: (context, deviceSnapshot) {
            if (deviceSnapshot.hasError) {
              return const Center(
                child: Text('Unable to load devices'),
              );
            }

            if (!deviceSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(),
              );
            }

            final rawDevices =
                deviceSnapshot.data!.snapshot.value;

            final devices = rawDevices is Map
                ? Map<String, dynamic>.from(rawDevices)
                : <String, dynamic>{};

            final fan = devices['fan'] == true;
            final light = devices['light'] == true;

            return ListView(
              padding: const EdgeInsets.all(16),

              children: [
                const Text(
                  'Welcome Home!',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                const Text('Your home at a glance'),

                const SizedBox(height: 24),

                Row(
                  children: [
                    Expanded(
                      child: sensorCard(
                        'Temperature',
                        '${temperature.toStringAsFixed(1)} °C',
                        Icons.thermostat,
                        Colors.orange,
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: sensorCard(
                        'Humidity',
                        '${humidity.toStringAsFixed(1)}%',
                        Icons.water_drop,
                        Colors.blue,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                const Text(
                  'Device Controls',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                deviceTile(
                  'Fan',
                  Icons.air,
                  fan,
                  (value) => updateDevice('fan', value),
                ),

                deviceTile(
                  'Light',
                  Icons.lightbulb_outline,
                  light,
                  (value) => updateDevice('light', value),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // =====================================
  // DEVICES SCREEN
  // =====================================

  Widget buildDevices() {
    return StreamBuilder<DatabaseEvent>(
      stream: deviceCommandsRef.onValue,

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Unable to load devices'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final rawData = snapshot.data!.snapshot.value;

        final devices = rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : <String, dynamic>{};

        final fan = devices['fan'] == true;
        final light = devices['light'] == true;

        return ListView(
          padding: const EdgeInsets.all(16),

          children: [
            const Text(
              'Device Management',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Monitor and control your smart devices',
            ),

            const SizedBox(height: 24),

            deviceManagementCard(
              title: 'Smart Fan',
              room: 'Living Room',
              icon: Icons.air,
              isOn: fan,
              onChanged: (value) =>
                  updateDevice('fan', value),
            ),

            deviceManagementCard(
              title: 'Smart Light',
              room: 'Bedroom',
              icon: Icons.lightbulb,
              isOn: light,
              onChanged: (value) =>
                  updateDevice('light', value),
            ),
          ],
        );
      },
    );
  }

  // =====================================
  // DEVICE MANAGEMENT CARD
  // =====================================

  Widget deviceManagementCard({
    required String title,
    required String room,
    required IconData icon,
    required bool isOn,
    required ValueChanged<bool> onChanged,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),

      child: Padding(
        padding: const EdgeInsets.all(16),

        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              child: Icon(icon, size: 28),
            ),

            const SizedBox(width: 16),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),

                  Text(
                    room,
                    style: const TextStyle(
                      color: Colors.grey,
                    ),
                  ),

                  Text(
                    isOn ? 'Currently ON' : 'Currently OFF',
                  ),
                ],
              ),
            ),

            Switch(
              value: isOn,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }

  // =====================================
  // ANALYTICS SCREEN
  // =====================================

  Widget buildAnalytics() {
    Query historyQuery =
        smartHomeRef.child('history');

    if (selectedDate != null) {
      final startDate = DateTime(
        selectedDate!.year,
        selectedDate!.month,
        selectedDate!.day,
      );

      final endDate = startDate
          .add(const Duration(days: 1))
          .subtract(const Duration(milliseconds: 1));

      historyQuery = historyQuery
          .orderByChild('timestamp')
          .startAt(startDate.millisecondsSinceEpoch)
          .endAt(endDate.millisecondsSinceEpoch);
    } else {
      historyQuery = historyQuery
          .orderByChild('timestamp')
          .limitToLast(20);
    }

    return StreamBuilder<DatabaseEvent>(
      stream: historyQuery.onValue,

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Unable to load sensor history'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final rawData = snapshot.data!.snapshot.value;

        if (rawData == null || rawData is! Map) {
          return ListView(
            padding: const EdgeInsets.all(16),

            children: [
              const Text(
                'Sensor Analytics',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 20),

              dateFilterButton(),

              const SizedBox(height: 30),

              const Center(
                child: Text(
                  'No readings found for this date.',
                ),
              ),
            ],
          );
        }

        final readings = rawData.values
            .whereType<Map>()
            .map(
              (item) => Map<String, dynamic>.from(item),
            )
            .toList();

        readings.sort(
          (a, b) =>
              (a['timestamp'] as num)
                  .compareTo(b['timestamp'] as num),
        );

        if (readings.isEmpty) {
          return const Center(
            child: Text('No sensor readings available.'),
          );
        }

        final temperatureSpots = <FlSpot>[];
        final humiditySpots = <FlSpot>[];

        for (int i = 0; i < readings.length; i++) {
          final temp =
              (readings[i]['temperature'] as num?)?.toDouble() ?? 0;

          final hum =
              (readings[i]['humidity'] as num?)?.toDouble() ?? 0;

          temperatureSpots.add(
            FlSpot(i.toDouble(), temp),
          );

          humiditySpots.add(
            FlSpot(i.toDouble(), hum),
          );
        }

        final latest = readings.last;

        final currentTemp =
            (latest['temperature'] as num).toDouble();

        final currentHumidity =
            (latest['humidity'] as num).toDouble();

        return ListView(
          padding: const EdgeInsets.all(16),

          children: [
            const Text(
              'Sensor Analytics',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              '${readings.length} sensor readings',
              style: const TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 16),

            dateFilterButton(),

            const SizedBox(height: 20),

            Row(
              children: [
                Expanded(
                  child: sensorCard(
                    'Temperature',
                    '${currentTemp.toStringAsFixed(1)} °C',
                    Icons.thermostat,
                    Colors.orange,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: sensorCard(
                    'Humidity',
                    '${currentHumidity.toStringAsFixed(1)}%',
                    Icons.water_drop,
                    Colors.blue,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            const Text(
              'Temperature History',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            historyChart(
              spots: temperatureSpots,
              lineColor: Colors.orange,
              unit: '°C',
            ),

            const SizedBox(height: 28),

            const Text(
              'Humidity History',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            historyChart(
              spots: humiditySpots,
              lineColor: Colors.blue,
              unit: '%',
            ),
          ],
        );
      },
    );
  }

  // =====================================
  // ACTIVITY HISTORY SCREEN
  // =====================================

  Widget buildActivity() {
    final Query activityQuery = smartHomeRef
        .child('deviceActivity')
        .orderByChild('timestamp')
        .limitToLast(50);

    return StreamBuilder<DatabaseEvent>(
      stream: activityQuery.onValue,

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Unable to load activity history'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final rawData = snapshot.data!.snapshot.value;

        if (rawData == null || rawData is! Map) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: const [
              Text(
                'Device Activity History',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 24),
              Center(
                child: Text('No device activity found yet.'),
              ),
            ],
          );
        }

        final activities = rawData.values
            .whereType<Map>()
            .map(
              (item) => Map<String, dynamic>.from(item),
            )
            .toList();

        activities.sort((a, b) {
          final timeA =
              (a['timestamp'] as num?)?.toInt() ?? 0;
          final timeB =
              (b['timestamp'] as num?)?.toInt() ?? 0;

          return timeB.compareTo(timeA);
        });

        return ListView(
          padding: const EdgeInsets.all(16),

          children: [
            const Text(
              'Device Activity History',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              '${activities.length} recent activities',
              style: const TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 20),

            ...activities.map((activity) {
              final device =
                  activity['device']?.toString() ?? 'Unknown';

              final status =
                  activity['status']?.toString() ?? 'Unknown';

              final timestamp =
                  (activity['timestamp'] as num?)?.toInt();

              final isOn = status.toUpperCase() == 'ON';

              final isFan =
                  device.toLowerCase() == 'fan';

              final icon = isFan
                  ? Icons.air
                  : Icons.lightbulb_outline;

              final color =
                  isOn ? Colors.green : Colors.grey;

              final dateText = timestamp == null
                  ? 'Time unavailable'
                  : DateTime
                      .fromMillisecondsSinceEpoch(timestamp)
                      .toLocal()
                      .toString()
                      .substring(0, 19);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),

                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        color.withValues(alpha: 0.12),

                    child: Icon(
                      icon,
                      color: color,
                    ),
                  ),

                  title: Text(
                    device,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  subtitle: Text(dateText),

                  trailing: Chip(
                    label: Text(status),

                    backgroundColor:
                        color.withValues(alpha: 0.12),

                    labelStyle: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  // =====================================
  // DATE FILTER
  // =====================================

  Widget dateFilterButton() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.calendar_month),

            label: Text(
              selectedDate == null
                  ? 'Select Date'
                  : '${selectedDate!.day}/'
                    '${selectedDate!.month}/'
                    '${selectedDate!.year}',
            ),

            onPressed: () async {
              final pickedDate = await showDatePicker(
                context: context,
                initialDate: selectedDate ?? DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );

              if (pickedDate != null && mounted) {
                setState(() {
                  selectedDate = pickedDate;
                });
              }
            },
          ),
        ),

        if (selectedDate != null) ...[
          const SizedBox(width: 8),

          IconButton(
            tooltip: 'Clear date filter',

            onPressed: () {
              setState(() {
                selectedDate = null;
              });
            },

            icon: const Icon(Icons.clear),
          ),
        ],
      ],
    );
  }

  // =====================================
  // HISTORY CHART
  // =====================================

  Widget historyChart({
    required List<FlSpot> spots,
    required Color lineColor,
    required String unit,
  }) {
    if (spots.isEmpty) {
      return const Text('No readings available');
    }

    double minY = spots.first.y;
    double maxY = spots.first.y;

    for (final spot in spots) {
      minY = min(minY, spot.y);
      maxY = max(maxY, spot.y);
    }

    final padding =
        max(1.0, (maxY - minY) * 0.2);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 20, 18, 12),

        child: SizedBox(
          height: 220,

          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: max(1, spots.length - 1).toDouble(),

              minY: minY - padding,
              maxY: maxY + padding,

              gridData: FlGridData(show: true),

              borderData: FlBorderData(show: false),

              titlesData: FlTitlesData(
                topTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),

                rightTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),

                leftTitles: AxisTitles(
                  axisNameWidget: Text(unit),

                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 42,
                  ),
                ),

                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,

                    interval: spots.length > 5
                        ? (spots.length / 4).ceilToDouble()
                        : 1,

                    getTitlesWidget: (value, meta) {
                      return SideTitleWidget(
                        meta: meta,

                        child: Text(
                          value.toInt().toString(),
                          style: const TextStyle(fontSize: 10),
                        ),
                      );
                    },
                  ),
                ),
              ),

              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: lineColor,
                  barWidth: 3,

                  dotData: FlDotData(show: true),

                  belowBarData: BarAreaData(
                    show: true,
                    color: lineColor.withValues(alpha: 0.12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =====================================
  // SETTINGS SCREEN
  // =====================================

  Widget buildSettings() {
    return const Center(
      child: Text(
        'Settings\n\nSmart Home IoT',
        textAlign: TextAlign.center,

        style: TextStyle(fontSize: 20),
      ),
    );
  }

  // =====================================
  // SENSOR CARD
  // =====================================

  Widget sensorCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),

        child: Column(
          children: [
            Icon(
              icon,
              color: color,
              size: 35,
            ),

            const SizedBox(height: 12),

            Text(title),

            const SizedBox(height: 8),

            Text(
              value,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =====================================
  // DEVICE CONTROL TILE
  // =====================================

  Widget deviceTile(
    String title,
    IconData icon,
    bool isOn,
    ValueChanged<bool> onChanged,
  ) {
    return Card(
      child: SwitchListTile(
        secondary: Icon(icon),
        title: Text(title),
        subtitle: Text(isOn ? 'ON' : 'OFF'),
        value: isOn,
        onChanged: onChanged,
      ),
    );
  }

}
