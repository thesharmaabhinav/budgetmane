import 'xp_header_data.dart';

/// What the You tab's Progress section shows: the XP header's level, XP and
/// streak, plus the total XP. Derived in memory and never stored (AD-2).
final class YouProgressData {
  const YouProgressData({required this.header, required this.totalXp});

  final XpHeaderData header;

  /// All XP earned, from 0.
  final int totalXp;

  @override
  bool operator ==(Object other) =>
      other is YouProgressData &&
      other.header == header &&
      other.totalXp == totalXp;

  @override
  int get hashCode => Object.hash(header, totalXp);

  @override
  String toString() => 'YouProgressData($header, total $totalXp XP)';
}
