import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('returns to the default cat and keeps purchases', () async {
    final store = MedicationStore()
      ..coins = 100
      ..ownedSkins = {'siamese'};
    await store.equipSkin('siamese');
    expect(store.equippedSkin, 'siamese');

    await store.equipSkin('default');
    expect(store.equippedSkin, 'default');
    expect(store.ownedSkins, contains('siamese'));
  });

  test('removes and re-equips an accessory without charging again', () async {
    final store = MedicationStore()..coins = 25;
    expect(await store.buyItem('pink_bow', 25), isTrue);
    expect(store.coins, 0);

    await store.equipItem('default');
    expect(store.equippedItem, 'default');

    await store.equipItem('pink_bow');
    expect(store.equippedItem, 'pink_bow');
    expect(store.coins, 0);
  });

  test('retired crown cannot be bought or equipped again', () async {
    final store = MedicationStore()
      ..coins = 100
      ..ownedItems = {'default', 'flower_crown'};
    expect(await store.buyItem('flower_crown', 50), isFalse);
    await store.equipItem('flower_crown');
    expect(store.equippedItem, 'default');
    expect(store.ownedItems, contains('flower_crown'));
    expect(store.coins, 100);
  });

  test('cannot equip what was not bought', () async {
    final store = MedicationStore();
    await store.equipItem('flower_crown');
    await store.equipSkin('bombay');
    expect(store.equippedItem, 'default');
    expect(store.equippedSkin, 'default');
  });
}
