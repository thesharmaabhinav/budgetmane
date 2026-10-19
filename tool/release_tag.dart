// Validates a release tag against pubspec.yaml for .github/workflows/release.yml
// (Story 1.15, AD-13).
//
// Usage: dart run tool/release_tag.dart <tag> <pubspec path>
//
// Prints `version=`, `prerelease=` and `build_number=` lines for
// $GITHUB_OUTPUT, or exits 1 with a message when the tag is not a valid
// `v<semver>` tag or does not match the pubspec version name.
import 'dart:io';

/// A validated release tag.
class ReleaseTag {
  const ReleaseTag({
    required this.version,
    required this.prerelease,
    required this.buildNumber,
  });

  /// The tag without its leading `v`; equals the pubspec version name.
  final String version;

  /// True when the major version is 0 or the version has a pre-release suffix.
  final bool prerelease;

  /// The pubspec build number (the part after `+`), Flutter's versionCode.
  final int buildNumber;
}

final _tagPattern = RegExp(
  r'^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
);

final _pubspecVersionPattern = RegExp(r'^([^+\s]+)\+(\d+)$');

final _versionLine = RegExp(
  r'''^version:\s*['"]?([^'"\s#]+)''',
  multiLine: true,
);

/// The largest pubspec build number whose per-ABI versionCode
/// (`build × 10 + abi`, abi ≤ 3) stays within Android's 2100000000 limit.
const maxBuildNumber = 209999999;

/// Validates [tag] (for example `v0.1.0`) against [pubspecVersion] (the
/// `version:` value of pubspec.yaml, for example `0.1.0+1`).
///
/// Throws a [FormatException] with a message when the tag is not a
/// `v<semver>` tag without build metadata, when a numeric pre-release
/// identifier has a leading zero, when the pubspec version has no build
/// number, or when the tag without `v` differs from the pubspec version name.
ReleaseTag parseReleaseTag(String tag, String pubspecVersion) {
  final match = _tagPattern.firstMatch(tag);
  if (match == null) {
    throw FormatException(
      'Tag "$tag" is not v<major>.<minor>.<patch>[-<pre-release>] '
      '(no leading zeros, no +build part).',
    );
  }
  final suffix = match.group(4);
  if (suffix != null) {
    for (final identifier in suffix.substring(1).split('.')) {
      if (RegExp(r'^\d+$').hasMatch(identifier) &&
          identifier.length > 1 &&
          identifier.startsWith('0')) {
        throw FormatException(
          'Tag "$tag" has a numeric pre-release identifier with a leading '
          'zero: "$identifier".',
        );
      }
    }
  }

  final pubspec = _pubspecVersionPattern.firstMatch(pubspecVersion.trim());
  if (pubspec == null) {
    throw FormatException(
      'pubspec.yaml version "$pubspecVersion" is not <name>+<build number>.',
    );
  }
  final versionName = pubspec.group(1)!;
  final buildNumber = int.parse(pubspec.group(2)!);
  final version = tag.substring(1);
  if (version != versionName) {
    throw FormatException(
      'Tag "$tag" is version $version, but pubspec.yaml version is '
      '$versionName. Bump pubspec.yaml or fix the tag.',
    );
  }
  if (buildNumber < 1 || buildNumber > maxBuildNumber) {
    throw FormatException(
      'pubspec.yaml build number $buildNumber must be between 1 and '
      '$maxBuildNumber.',
    );
  }

  return ReleaseTag(
    version: version,
    prerelease: match.group(1) == '0' || suffix != null,
    buildNumber: buildNumber,
  );
}

/// Reads the `version:` value from the text of a pubspec.yaml.
String readPubspecVersion(String pubspecSource) {
  final match = _versionLine.firstMatch(pubspecSource);
  if (match == null) {
    throw const FormatException('pubspec.yaml has no version: line.');
  }
  return match.group(1)!;
}

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln(
      'Usage: dart run tool/release_tag.dart <tag> <pubspec path>',
    );
    exit(1);
  }
  try {
    final pubspecVersion = readPubspecVersion(File(args[1]).readAsStringSync());
    final release = parseReleaseTag(args[0], pubspecVersion);
    stdout
      ..writeln('version=${release.version}')
      ..writeln('prerelease=${release.prerelease}')
      ..writeln('build_number=${release.buildNumber}');
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exit(1);
  } on FileSystemException catch (e) {
    stderr.writeln('Cannot read ${args[1]}: ${e.message}');
    exit(1);
  }
}
