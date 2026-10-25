/// The running app's version: the pubspec version name (`0.1.0`) and build
/// number (the `+N`), as the build reports them. Never the per-ABI
/// versionCode.
final class AppVersion {
  const AppVersion(this.name, this.buildNumber);

  final String name;
  final int buildNumber;

  @override
  bool operator ==(Object other) =>
      other is AppVersion &&
      other.name == name &&
      other.buildNumber == buildNumber;

  @override
  int get hashCode => Object.hash(name, buildNumber);

  @override
  String toString() => 'AppVersion($name, $buildNumber)';
}
