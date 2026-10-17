import 'package:budgetmane/state/registries/ordered_registry.dart';
import 'package:flutter_test/flutter_test.dart';

enum _Slot { a, b }

void main() {
  group('OrderedRegistry', () {
    test('returns entries sorted by order, not registration order', () {
      final r = OrderedRegistry<String>()
        ..register('second', 20, 'twenty')
        ..register('first', 10, 'ten');
      expect(r.entries, ['ten', 'twenty']);
    });

    test('an empty registry has no entries', () {
      expect(OrderedRegistry<int>().entries, isEmpty);
    });

    test('a duplicate id throws ArgumentError', () {
      final r = OrderedRegistry<String>()..register('x', 10, 'a');
      expect(() => r.register('x', 20, 'b'), throwsArgumentError);
      expect(r.entries, ['a']);
    });

    test('a duplicate order throws ArgumentError', () {
      final r = OrderedRegistry<String>()..register('x', 10, 'a');
      expect(() => r.register('y', 10, 'b'), throwsArgumentError);
      expect(r.entries, ['a']);
    });

    test('entries cannot be modified', () {
      final r = OrderedRegistry<String>()..register('x', 10, 'a');
      expect(() => r.entries.add('b'), throwsUnsupportedError);
    });
  });

  group('SlotRegistry', () {
    test('returns the value in a slot and null for an empty slot', () {
      final r = SlotRegistry<_Slot, String>()..register(_Slot.b, 'bee');
      expect(r[_Slot.b], 'bee');
      expect(r[_Slot.a], isNull);
    });

    test('reusing a slot throws ArgumentError', () {
      final r = SlotRegistry<_Slot, String>()..register(_Slot.a, 'one');
      expect(() => r.register(_Slot.a, 'two'), throwsArgumentError);
      expect(r[_Slot.a], 'one');
    });
  });
}
