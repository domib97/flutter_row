class RowingData {
  final double strokeRate;
  final int strokeCount;
  final int totalDistance;
  final int instantaneousPace;
  final int instantaneousPower;
  final int totalEnergy;
  final int energyPerHour;
  final int energyPerMinute;
  final int heartRate;
  final int elapsedTime;

  RowingData({
    required this.strokeRate,
    required this.strokeCount,
    required this.totalDistance,
    required this.instantaneousPace,
    required this.instantaneousPower,
    required this.totalEnergy,
    required this.energyPerHour,
    required this.energyPerMinute,
    required this.heartRate,
    required this.elapsedTime,
  });

  factory RowingData.fromBytes(List<int> bytes) {
    // The data format from your logs:
    // Bytes 2-3: Stroke Rate (multiplied by 2)
    // Bytes 4-5: Stroke Count
    // Bytes 6-7: Total Distance (meters)
    // Bytes 8-9: Instantaneous Pace (seconds per 500m)
    // Bytes 10-11: Instantaneous Power (watts)
    // Bytes 12-13: Total Energy (kcal)
    // Bytes 14-15: Energy Per Hour (kcal)
    // Byte 16: Energy Per Minute (kcal)
    // Byte 17: Heart Rate (bpm)
    // Bytes 18-19: Elapsed Time (seconds)

    return RowingData(
      strokeRate: (bytes[2] | (bytes[3] << 8)) / 2.0,
      strokeCount: bytes[4] | (bytes[5] << 8),
      totalDistance: bytes[6] | (bytes[7] << 8),
      instantaneousPace: bytes[8] | (bytes[9] << 8),
      instantaneousPower: bytes[10] | (bytes[11] << 8),
      totalEnergy: bytes[12] | (bytes[13] << 8),
      energyPerHour: bytes[14] | (bytes[15] << 8),
      energyPerMinute: bytes[16],
      heartRate: bytes[17],
      elapsedTime: bytes[18] | (bytes[19] << 8),
    );
  }

  String get formattedPace {
    if (instantaneousPace == 65535) return '--:--';
    int minutes = instantaneousPace ~/ 60;
    int seconds = instantaneousPace % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedElapsedTime {
    int minutes = elapsedTime ~/ 60;
    int seconds = elapsedTime % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}