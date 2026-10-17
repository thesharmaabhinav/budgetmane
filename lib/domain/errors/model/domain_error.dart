/// Base type for every error a domain rule or model throws.
///
/// The UI maps each subclass to a localized message and never shows
/// [toString] to the user.
abstract class DomainError implements Exception {
  const DomainError();
}
