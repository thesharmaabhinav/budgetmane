/// Values registered under a unique id and a unique order, read back sorted
/// by order.
///
/// Flutter-free (AD-1): the value type is generic so `ui/` can register
/// widget builders and `state/` can register writes.
class OrderedRegistry<T> {
  final Map<String, ({int order, T value})> _byId = {};

  /// Adds [value] under [id] at [order].
  ///
  /// Throws an [ArgumentError] when [id] or [order] is already registered.
  void register(String id, int order, T value) {
    if (_byId.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'is already registered');
    }
    if (_byId.values.any((e) => e.order == order)) {
      throw ArgumentError.value(order, 'order', 'is already registered');
    }
    _byId[id] = (order: order, value: value);
  }

  /// Every registered value, lowest order first.
  List<T> get entries {
    final sorted = _byId.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return List.unmodifiable([for (final e in sorted) e.value]);
  }
}

/// At most one value per slot of the enum [S].
class SlotRegistry<S extends Enum, T> {
  final Map<S, T> _bySlot = {};

  /// Puts [value] in [slot].
  ///
  /// Throws an [ArgumentError] when [slot] already holds a value.
  void register(S slot, T value) {
    if (_bySlot.containsKey(slot)) {
      throw ArgumentError.value(slot, 'slot', 'is already registered');
    }
    _bySlot[slot] = value;
  }

  /// The value in [slot], or null when the slot is empty.
  T? operator [](S slot) => _bySlot[slot];
}
