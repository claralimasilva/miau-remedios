import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _backup({
  required List<String> ownedSkins,
  required String equippedSkin,
  required List<String> ownedItems,
  required String equippedItem,
}) =>
    {
      'format': 'miau-remedios-backup',
      'schemaVersion': 1,
      'medications': <Object>[],
      'history': <Object>[],
      'coins': 7,
      'ownedSkins': ownedSkins,
      'equippedSkin': equippedSkin,
      'ownedItems': ownedItems,
      'equippedItem': equippedItem,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store
      ..coins = 0
      ..ownedSkins = {'default'}
      ..equippedSkin = 'default'
      ..ownedItems = {'default'}
      ..equippedItem = 'default'
      ..themePreference = 'light';
  });

  group('catálogo', () {
    test('tem exatamente os IDs e preços combinados', () {
      expect({
        for (final s in mascotSkins) s.id: s.price
      }, {
        'default': 0,
        'siamese': 60,
        'persian': 80,
        'maine_coon': 100,
        'ragdoll': 120,
        'bengal': 140,
        'scottish_fold': 160,
        'bombay': 180,
        'injection': 100,
        'calendar': 100,
        'sleepy': 100,
      });
      expect({for (final a in mascotAccessories) a.id: a.price},
          {'pink_bow': 25, 'starry_theme': 80});
    });

    test('separa padrão, raças, temáticas e acessórios', () {
      List<String> ids(MascotGroup group) => [
            for (final p in [...mascotSkins, ...mascotAccessories])
              if (p.group == group) p.id
          ];
      expect(ids(MascotGroup.standard), ['default']);
      expect(ids(MascotGroup.breed), [
        'siamese',
        'persian',
        'maine_coon',
        'ragdoll',
        'bengal',
        'scottish_fold',
        'bombay'
      ]);
      expect(ids(MascotGroup.themed), ['injection', 'calendar', 'sleepy']);
      expect(ids(MascotGroup.accessory), ['pink_bow', 'starry_theme']);
    });

    test('usa só as cópias derivadas em assets/miau', () {
      expect(mascotSkinById('sleepy')!.asset, 'assets/miau/cat_sleepy.webp');
      expect(
          mascotAccessoryById('pink_bow')!.asset, 'assets/miau/pink_bow.webp');
    });

    test('a tabela de posições cobre toda skin e todo acessório', () {
      for (final skin in mascotSkins) {
        for (final accessory in mascotAccessories) {
          expect(accessoryPlacements[skin.id]?[accessory.id], isNotNull,
              reason: '${skin.id} + ${accessory.id}');
        }
      }
    });
  });

  group('combinações indisponíveis', () {
    const table = {
      'siamese': {
        'pink_bow': AccessoryPlacement.unavailable(),
        'starry_theme': AccessoryPlacement(0, 0, 0.3, 0),
      },
    };

    test('não são desenhadas juntas', () {
      expect(
          isAccessoryAvailable('siamese', 'pink_bow', table: table), isFalse);
      expect(isAccessoryAvailable('siamese', 'starry_theme', table: table),
          isTrue);
      // Ausente da tabela também conta como indisponível.
      expect(isAccessoryAvailable('bombay', 'pink_bow', table: table), isFalse);
      // "Sem acessório" sempre pode.
      expect(isAccessoryAvailable('siamese', 'default', table: table), isTrue);

      final look = resolveMascotLook('siamese', 'pink_bow', table: table);
      expect(look.skin, 'siamese');
      expect(look.accessory, 'default');
      expect(resolveMascotLook('siamese', 'starry_theme', table: table),
          (skin: 'siamese', accessory: 'starry_theme'));
    });

    test('Agenda em dia não sobrepõe dois laços', () {
      expect(isAccessoryAvailable('calendar', 'pink_bow'), isFalse);
      expect(resolveMascotLook('calendar', 'pink_bow'),
          (skin: 'calendar', accessory: 'default'));
      expect(resolveMascotLook('siamese', 'pink_bow').accessory, 'pink_bow');
    });

    test('na tabela real, só o que está disponível é desenhado', () {
      for (final skin in mascotSkins) {
        for (final accessory in mascotAccessories) {
          final available = isAccessoryAvailable(skin.id, accessory.id);
          final look = resolveMascotLook(skin.id, accessory.id);
          expect(look.accessory, available ? accessory.id : 'default');
        }
      }
    });
  });

  group('IDs desconhecidos ou não comprados', () {
    test('caem no padrão ao carregar, sem apagar compras', () async {
      SharedPreferences.setMockInitialValues({
        'miau_owned_skins_v1': ['default', 'siamese', 'tuxedo'],
        'miau_equipped_skin_v1': 'tuxedo',
        'miau_owned_items_v1': ['default', 'pink_bow', 'party_hat'],
        'miau_equipped_item_v1': 'party_hat',
      });
      final loaded = MedicationStore();
      await loaded.load();
      expect(loaded.equippedSkin, 'default');
      expect(loaded.equippedItem, 'default');
      expect(loaded.ownedSkins, containsAll(['siamese', 'tuxedo']));
      expect(loaded.ownedItems, containsAll(['pink_bow', 'party_hat']));
    });

    test('item equipado sem compra cai no padrão ao carregar', () async {
      SharedPreferences.setMockInitialValues({
        'miau_owned_skins_v1': ['default'],
        'miau_equipped_skin_v1': 'bombay',
        'miau_owned_items_v1': ['default'],
        'miau_equipped_item_v1': 'starry_theme',
      });
      final loaded = MedicationStore();
      await loaded.load();
      expect(loaded.equippedSkin, 'default');
      expect(loaded.equippedItem, 'default');
    });

    test('coroa retirada deixa de ser equipada sem apagar compra', () async {
      SharedPreferences.setMockInitialValues({
        'miau_coins_v1': 12,
        'miau_owned_skins_v1': ['default', 'bombay'],
        'miau_equipped_skin_v1': 'bombay',
        'miau_owned_items_v1': ['default', 'flower_crown'],
        'miau_equipped_item_v1': 'flower_crown',
      });
      final loaded = MedicationStore();
      await loaded.load();
      expect(loaded.coins, 12);
      expect(loaded.equippedSkin, 'bombay');
      expect(loaded.equippedItem, 'default');
      expect(loaded.ownedItems, contains('flower_crown'));
      expect(mascotAccessoryById('flower_crown'), isNull);
      for (final skin in mascotSkins) {
        expect(resolveMascotLook(skin.id, 'flower_crown').accessory, 'default');
      }
    });

    test('restaura backup com coroa retirada sem alterar saldo', () async {
      final restored = MedicationStore();
      await restored.restoreBackupData(_backup(
        ownedSkins: ['default'],
        equippedSkin: 'default',
        ownedItems: ['default', 'flower_crown'],
        equippedItem: 'flower_crown',
      ));
      expect(restored.equippedItem, 'default');
      expect(restored.ownedItems, contains('flower_crown'));
      expect(restored.coins, 7);
    });

    test('caem no padrão ao restaurar backup, sem apagar compras', () async {
      final restored = MedicationStore();
      await restored.restoreBackupData(_backup(
        ownedSkins: ['default', 'calendar', 'tuxedo'],
        equippedSkin: 'tuxedo',
        ownedItems: ['default', 'pink_bow', 'party_hat'],
        equippedItem: 'party_hat',
      ));
      expect(restored.equippedSkin, 'default');
      expect(restored.equippedItem, 'default');
      expect(restored.ownedSkins, containsAll(['calendar', 'tuxedo']));
      expect(restored.ownedItems, containsAll(['pink_bow', 'party_hat']));
      expect(restored.coins, 7);
    });

    test('a exibição também ignora IDs desconhecidos', () {
      expect(displayableSkin('tuxedo', {'tuxedo'}), 'default');
      expect(displayableSkin('bombay', {'default'}), 'default');
      expect(displayableSkin('bombay', {'bombay'}), 'bombay');
      expect(displayableAccessory('party_hat', {'party_hat'}), 'default');
      expect(displayableAccessory('pink_bow', {'pink_bow'}), 'pink_bow');
      expect(resolveMascotLook('tuxedo', 'party_hat'),
          (skin: 'default', accessory: 'default'));
    });
  });

  group('CatFace', () {
    testWidgets('monta toda skin com todo acessório sem erro', (tester) async {
      final accessories = ['default', ...mascotAccessories.map((a) => a.id)];
      await tester.pumpWidget(MaterialApp(
        home: SingleChildScrollView(
          child: Wrap(children: [
            for (final skin in mascotSkins)
              for (final accessory in accessories)
                CatFace(size: 48, skinId: skin.id, accessoryId: accessory),
            // IDs desconhecidos e o que está equipado no store.
            const CatFace(size: 48, skinId: 'tuxedo', accessoryId: 'hat'),
            const CatFace(size: 48),
          ]),
        ),
      ));
      final errors = <Object>[];
      await tester.runAsync(() async {
        for (final element in find.byType(Image).evaluate()) {
          final image = element.widget as Image;
          await precacheImage(image.image, element,
              onError: (error, _) => errors.add(error));
        }
      });
      await tester.pump();
      expect(errors, isEmpty);
      expect(tester.takeException(), isNull);
      expect(find.byType(CatFace),
          findsNWidgets(mascotSkins.length * accessories.length + 2));
    });

    testWidgets('desenha o brilho das estrelas atrás do gato', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Center(
              child: CatFace(
                  size: 100, skinId: 'bombay', accessoryId: 'starry_theme'))));
      final images = tester
          .widgetList<MascotImage>(find.byType(MascotImage))
          .map((i) => i.asset)
          .toList();
      expect(images,
          ['assets/miau/starry_theme.webp', 'assets/miau/cat_bombay.webp']);
    });

    testWidgets('desenha laço na frente do gato', (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Center(
              child: CatFace(
                  size: 100, skinId: 'sleepy', accessoryId: 'pink_bow'))));
      final images = tester
          .widgetList<MascotImage>(find.byType(MascotImage))
          .map((i) => i.asset)
          .toList();
      expect(
          images, ['assets/miau/cat_sleepy.webp', 'assets/miau/pink_bow.webp']);
    });
  });

  group('loja', () {
    Future<void> pumpShop(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: SafeArea(child: CoinShopContent()))));
      await tester.pumpAndSettle();
    }

    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(finder, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    for (final mode in ['light', 'dark']) {
      testWidgets('loja e prévia em tela estreita e fonte ampliada ($mode)',
          (tester) async {
        store
          ..themePreference = mode
          ..coins = 100
          ..ownedSkins = {'default', 'calendar'}
          ..equippedSkin = 'calendar'
          ..ownedItems = {'default', 'pink_bow'}
          ..equippedItem = 'pink_bow';
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(body: CoinShopContent()),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // ListView builds children lazily. At 200% text scale the current
        // look may fill the initial viewport, so scroll to the notice.
        final notice = find.textContaining('acessório equipado está guardado');
        await reveal(tester, notice);
        expect(notice, findsOneWidget);
        expect(tester.takeException(), isNull);
        await reveal(tester, find.text('Siamês'));
        await tester.tap(find.text('Siamês'));
        await tester.pumpAndSettle();
        expect(find.text('Prévia'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(store.equippedItem, 'pink_bow');
        expect(store.coins, 100);
      });
    }

    testWidgets('mostra as três seções e o saldo', (tester) async {
      store.coins = 42;
      await pumpShop(tester);
      expect(find.text('42 🪙'), findsOneWidget);
      expect(find.text('Raças'), findsOneWidget);
      expect(find.text('Gato padrão'), findsWidgets);
      for (final text in ['Temáticas', 'Acessórios', 'Sem acessório']) {
        await reveal(tester, find.text(text));
        expect(find.text(text), findsOneWidget);
      }
    });

    testWidgets('compra desabilitada sem moedas suficientes', (tester) async {
      store.coins = 100;
      await pumpShop(tester);
      await reveal(tester, find.text('Bombay'));
      await tester.tap(find.text('Bombay'));
      await tester.pumpAndSettle();
      expect(find.text('Prévia'), findsOneWidget);
      final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Comprar por 180 moedas'));
      expect(button.onPressed, isNull);
      expect(find.textContaining('Faltam 80 moedas'), findsOneWidget);
      expect(store.ownedSkins, isNot(contains('bombay')));
    });

    testWidgets('prévia permite comprar e equipar', (tester) async {
      store.coins = 100;
      await pumpShop(tester);
      await tester.tap(find.text('Siamês'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comprar por 60 moedas'));
      await tester.pumpAndSettle();
      expect(store.coins, 40);
      expect(store.ownedSkins, contains('siamese'));
      expect(store.equippedSkin, 'siamese');
      expect(find.text('Em uso'), findsWidgets);
    });

    testWidgets('gato padrão e sem acessório continuam grátis', (tester) async {
      store
        ..ownedSkins = {'default', 'bengal'}
        ..equippedSkin = 'bengal'
        ..ownedItems = {'default', 'pink_bow'}
        ..equippedItem = 'pink_bow';
      await pumpShop(tester);
      final resetSkin = find.byKey(const ValueKey('shop-reset-skin'));
      final resetAccessory = find.byKey(const ValueKey('shop-reset-accessory'));
      await tester.tap(resetSkin);
      await tester.pumpAndSettle();
      expect(store.equippedSkin, 'default');
      await reveal(tester, resetAccessory);
      await tester.tap(resetAccessory);
      await tester.pumpAndSettle();
      expect(store.equippedItem, 'default');
      expect(store.ownedSkins, contains('bengal'));
      expect(store.ownedItems, contains('pink_bow'));
    });
  });
}
