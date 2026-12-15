part of '../main.dart';

// Mascote: catálogo da loja, posição dos acessórios e o widget [CatFace].
//
// As imagens exibidas são cópias derivadas em `assets/miau/`, geradas por
// `scripts/gerar_imagens.py` a partir dos originais em `assets/images/`.

/// ID do gato padrão e também de "sem acessório".
const mascotDefaultId = 'default';

/// Lado, em pixels, das imagens derivadas em `assets/miau/`.
const mascotAssetSide = 768;

enum MascotGroup { standard, breed, themed, accessory }

@immutable
class MascotProduct {
  const MascotProduct({
    required this.id,
    required this.title,
    required this.detail,
    required this.price,
    required this.group,
  });

  final String id;
  final String title;
  final String detail;

  /// Preço em moedas. O gato padrão é grátis.
  final int price;
  final MascotGroup group;

  bool get isAccessory => group == MascotGroup.accessory;

  String get asset =>
      isAccessory ? 'assets/miau/$id.webp' : 'assets/miau/cat_$id.webp';
}

/// Raças e temáticas ocupam o mesmo espaço (`equippedSkin`). Os IDs e preços
/// são os mesmos das versões anteriores e não podem mudar.
const mascotSkins = <MascotProduct>[
  MascotProduct(
      id: mascotDefaultId,
      title: 'Gato padrão',
      detail: 'O gatinho enfermeiro de sempre',
      price: 0,
      group: MascotGroup.standard),
  MascotProduct(
      id: 'siamese',
      title: 'Siamês',
      detail: 'Pelagem creme, máscara escura e olhos azuis',
      price: 60,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'persian',
      title: 'Persa',
      detail: 'Pelagem longa em tom perolado e focinho delicado',
      price: 80,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'maine_coon',
      title: 'Maine Coon',
      detail: 'Pelagem ruiva rajada, olhos verdes e orelhas tufadas',
      price: 100,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'ragdoll',
      title: 'Ragdoll',
      detail: 'Pelagem clara com máscara e olhos azuis',
      price: 120,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'bengal',
      title: 'Bengal',
      detail: 'Pelagem dourada com pintinhas marcantes',
      price: 140,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'scottish_fold',
      title: 'Scottish Fold',
      detail: 'Pelagem cinza-lilás e orelhinhas dobradas',
      price: 160,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'bombay',
      title: 'Bombay',
      detail: 'Pelagem preta brilhante e olhos cor de mel',
      price: 180,
      group: MascotGroup.breed),
  MascotProduct(
      id: 'injection',
      title: 'Hora da injeção',
      detail: 'Com caneta de aplicação e jaleco rosa',
      price: 100,
      group: MascotGroup.themed),
  MascotProduct(
      id: 'calendar',
      title: 'Agenda em dia',
      detail: 'Com cartela de comprimidos e calendário',
      price: 100,
      group: MascotGroup.themed),
  MascotProduct(
      id: 'sleepy',
      title: 'Soninho',
      detail: 'De pijama, gorro e despertador',
      price: 100,
      group: MascotGroup.themed),
];

/// Um acessório por vez, por cima da skin (`equippedItem`).
const mascotAccessories = <MascotProduct>[
  MascotProduct(
      id: 'pink_bow',
      title: 'Laço rosa',
      detail: 'Um laço delicado na orelha do gatinho',
      price: 25,
      group: MascotGroup.accessory),
  MascotProduct(
      id: 'flower_crown',
      title: 'Coroa de flores',
      detail: 'Florzinhas enfeitando a orelha',
      price: 50,
      group: MascotGroup.accessory),
  MascotProduct(
      id: 'starry_theme',
      title: 'Brilho das estrelas',
      detail: 'Estrelinhas ao redor do gatinho',
      price: 80,
      group: MascotGroup.accessory),
];

MascotProduct? mascotSkinById(String? id) {
  for (final skin in mascotSkins) {
    if (skin.id == id) return skin;
  }
  return null;
}

MascotProduct? mascotAccessoryById(String? id) {
  for (final item in mascotAccessories) {
    if (item.id == id) return item;
  }
  return null;
}

/// Skin que pode ser exibida: IDs desconhecidos (por exemplo, vindos de um
/// backup de outra versão) ou não comprados caem no gato padrão. A compra em
/// `ownedSkins` nunca é apagada por aqui.
String displayableSkin(String? id, Set<String> owned) => id != null &&
        mascotSkinById(id) != null &&
        (id == mascotDefaultId || owned.contains(id))
    ? id
    : mascotDefaultId;

/// Mesmo critério de [displayableSkin] para acessórios.
String displayableAccessory(String? id, Set<String> owned) =>
    id != null && mascotAccessoryById(id) != null && owned.contains(id)
        ? id
        : mascotDefaultId;

/// Posição de um acessório sobre uma skin, em frações do lado do gato.
///
/// O centro do acessório fica deslocado ([dx], [dy]) do centro do gato; o
/// lado da imagem do acessório (a tela inteira, 1254 px no original) é
/// [scale] vezes o lado do gato; [rotation] é em graus, sentido horário.
/// [behind] desenha o acessório atrás do gato.
@immutable
class AccessoryPlacement {
  const AccessoryPlacement(this.dx, this.dy, this.scale, this.rotation,
      {this.available = true, this.behind = false});

  /// Combinação que não funciona visualmente: a loja mostra indisponível e
  /// [CatFace] não desenha o acessório.
  const AccessoryPlacement.unavailable()
      : dx = 0,
        dy = 0,
        scale = 0,
        rotation = 0,
        available = false,
        behind = false;

  final double dx;
  final double dy;
  final double scale;
  final double rotation;
  final bool available;
  final bool behind;
}

// Quase todos os gatos usam touca de enfermagem e `sleepy` usa gorro. O laço e
// a coroa ficam na orelha livre, sem cobrir olhos nem a touca; o brilho das
// estrelas fica atrás do gato, como um fundo, para nunca cobrir o rosto.
const _starsBehind = AccessoryPlacement(0, 0, 1, 0, behind: true);

/// Tabela por skin e acessório. Ajustada olhando as composições geradas em
/// `docs/loja/` (veja `test/mascot_sheet_test.dart`).
const accessoryPlacements = <String, Map<String, AccessoryPlacement>>{
  'default': {
    'pink_bow': AccessoryPlacement(-0.255, -0.285, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.285, -0.258, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'siamese': {
    'pink_bow': AccessoryPlacement(-0.255, -0.285, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.285, -0.258, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'persian': {
    'pink_bow': AccessoryPlacement(-0.265, -0.28, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.29, -0.253, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'maine_coon': {
    'pink_bow': AccessoryPlacement(-0.27, -0.29, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.295, -0.258, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'ragdoll': {
    'pink_bow': AccessoryPlacement(-0.255, -0.285, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.285, -0.258, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'bengal': {
    'pink_bow': AccessoryPlacement(-0.265, -0.28, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.285, -0.258, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'scottish_fold': {
    'pink_bow': AccessoryPlacement(-0.265, -0.25, 0.24, -18),
    'flower_crown': AccessoryPlacement(-0.295, -0.238, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'bombay': {
    'pink_bow': AccessoryPlacement(-0.255, -0.285, 0.24, -22),
    'flower_crown': AccessoryPlacement(-0.285, -0.258, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'injection': {
    'pink_bow': AccessoryPlacement(-0.275, -0.265, 0.24, -24),
    'flower_crown': AccessoryPlacement(-0.3, -0.238, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'calendar': {
    // A ilustração já possui laço; não sobrepor um segundo.
    'pink_bow': AccessoryPlacement.unavailable(),
    'flower_crown': AccessoryPlacement(-0.295, -0.248, 0.34, -62),
    'starry_theme': _starsBehind,
  },
  'sleepy': {
    'pink_bow': AccessoryPlacement(0.29, -0.20, 0.24, 20),
    'flower_crown': AccessoryPlacement(0.305, -0.17, 0.34, 52),
    'starry_theme': _starsBehind,
  },
};

/// Posição do acessório na skin, ou `null` quando não há acessório.
/// Combinações ausentes da tabela contam como indisponíveis.
AccessoryPlacement? accessoryPlacementFor(String skinId, String accessoryId,
    {Map<String, Map<String, AccessoryPlacement>> table =
        accessoryPlacements}) {
  if (accessoryId == mascotDefaultId) return null;
  return table[skinId]?[accessoryId] ?? const AccessoryPlacement.unavailable();
}

/// Se o acessório pode ser usado com a skin. "Sem acessório" sempre pode.
bool isAccessoryAvailable(String skinId, String accessoryId,
        {Map<String, Map<String, AccessoryPlacement>> table =
            accessoryPlacements}) =>
    accessoryPlacementFor(skinId, accessoryId, table: table)?.available ?? true;

/// Aparência efetivamente desenhada: IDs desconhecidos caem no padrão e um
/// acessório indisponível para a skin não é desenhado.
({String skin, String accessory}) resolveMascotLook(
    String? skinId, String? accessoryId,
    {Map<String, Map<String, AccessoryPlacement>> table =
        accessoryPlacements}) {
  final skin = mascotSkinById(skinId)?.id ?? mascotDefaultId;
  var accessory = mascotAccessoryById(accessoryId)?.id ?? mascotDefaultId;
  if (!isAccessoryAvailable(skin, accessory, table: table)) {
    accessory = mascotDefaultId;
  }
  return (skin: skin, accessory: accessory);
}

int _mascotCacheWidth(BuildContext context, double logicalSide) {
  final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
  return (logicalSide * ratio).ceil().clamp(1, mascotAssetSide);
}

/// Imagem quadrada de um asset do mascote, decodificada no tamanho exibido.
class MascotImage extends StatelessWidget {
  const MascotImage(this.asset, {super.key, required this.size});

  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        cacheWidth: _mascotCacheWidth(context, size),
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
}

/// Gatinho com a skin e o acessório escolhidos. Sem argumentos, usa o que
/// está equipado no [store].
class CatFace extends StatelessWidget {
  const CatFace({super.key, this.size = 64, this.skinId, this.accessoryId});
  final double size;
  final String? skinId;
  final String? accessoryId;

  @override
  Widget build(BuildContext context) {
    final look = resolveMascotLook(
      skinId ?? displayableSkin(store.equippedSkin, store.ownedSkins),
      accessoryId ?? displayableAccessory(store.equippedItem, store.ownedItems),
    );
    final skin = mascotSkinById(look.skin)!;
    final cat = MascotImage(skin.asset, size: size);
    final placement = accessoryPlacementFor(look.skin, look.accessory);
    final accessory = mascotAccessoryById(look.accessory);
    final children = <Widget>[Positioned.fill(child: cat)];
    if (placement != null && accessory != null) {
      final side = size * placement.scale;
      final layer = Positioned(
        left: (0.5 + placement.dx) * size - side / 2,
        top: (0.5 + placement.dy) * size - side / 2,
        width: side,
        height: side,
        child: Transform.rotate(
          angle: placement.rotation * math.pi / 180,
          child: MascotImage(accessory.asset, size: side),
        ),
      );
      placement.behind ? children.insert(0, layer) : children.add(layer);
    }
    return Semantics(
      image: true,
      label: accessory == null
          ? 'Gatinho ${skin.title}'
          : 'Gatinho ${skin.title} com ${accessory.title}',
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(clipBehavior: Clip.none, children: children),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          CatFace(size: 70),
          const SizedBox(height: 10),
          Text(text,
              textAlign: TextAlign.center, style: TextStyle(color: muted)),
        ]),
      );
}
