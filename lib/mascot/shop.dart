part of '../main.dart';

Future<void> openCoinShop(BuildContext context) async {
  const goods =
      <({String id, String title, String detail, int price, IconData icon})>[
    (
      id: 'pink_bow',
      title: 'Laço rosa',
      detail: 'Um laço delicado para o gatinho',
      price: 25,
      icon: Icons.favorite
    ),
    (
      id: 'flower_crown',
      title: 'Coroa de flores',
      detail: 'Uma coroa florida',
      price: 50,
      icon: Icons.local_florist
    ),
    (
      id: 'starry_theme',
      title: 'Brilho das estrelas',
      detail: 'Pequenos brilhos ao redor do gatinho',
      price: 80,
      icon: Icons.auto_awesome
    ),
  ];
  const skins = <({String id, String title, String detail, int price})>[
    (
      id: 'siamese',
      title: 'Siamês',
      detail: 'Pelagem creme, máscara escura e olhos azuis',
      price: 60
    ),
    (
      id: 'persian',
      title: 'Persa',
      detail: 'Pelagem longa em tom perolado e focinho delicado',
      price: 80
    ),
    (
      id: 'maine_coon',
      title: 'Maine Coon',
      detail: 'Pelagem ruiva rajada, olhos verdes e orelhas tufadas',
      price: 100
    ),
    (
      id: 'ragdoll',
      title: 'Ragdoll',
      detail: 'Pelagem clara com máscara e olhos azuis',
      price: 120
    ),
    (
      id: 'bengal',
      title: 'Bengal',
      detail: 'Pelagem dourada com pintinhas marcantes',
      price: 140
    ),
    (
      id: 'scottish_fold',
      title: 'Scottish Fold',
      detail: 'Pelagem cinza-lilás e orelhinhas dobradas',
      price: 160
    ),
    (
      id: 'bombay',
      title: 'Bombay',
      detail: 'Pelagem preta brilhante e olhos cor de mel',
      price: 180
    ),
  ];
  await showMiauDialog<void>(
    context: context,
    builder: (ctx) => AnimatedBuilder(
      animation: store,
      builder: (ctx, _) => AlertDialog(
        backgroundColor: blush,
        title: Row(children: [
          const Icon(Icons.storefront, color: Color(0xFFC0447B)),
          const SizedBox(width: 8),
          const Text('Loja do gatinho')
        ]),
        content: SizedBox(
          width: 380,
          height: MediaQuery.of(ctx).size.height * 0.58,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Text('Você tem ${store.coins} moedas',
                  style: TextStyle(color: pink, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Text('Skins de raças',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text(
                  'Compre uma aparência e equipe para trocar o visual do seu gatinho.',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 8),
              _ShopResetTile(
                label: 'Gato padrão',
                inUse: store.equippedSkin == 'default',
                onUse: () => store.equipSkin('default'),
                leading: CatFace(
                    size: 52, skinId: 'default', accessoryId: 'default'),
              ),
              ...skins.map((skin) {
                final owned = store.ownedSkins.contains(skin.id);
                final equipped = store.equippedSkin == skin.id;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CatFace(
                      size: 52, skinId: skin.id, accessoryId: 'default'),
                  title: Text(skin.title,
                      style:
                          TextStyle(color: ink, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    owned
                        ? (equipped ? 'Em uso' : 'Já adquirido')
                        : '${skin.detail} · ${skin.price} moedas',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                  trailing: owned
                      ? (equipped
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : TextButton(
                              onPressed: () => store.equipSkin(skin.id),
                              child: const Text('Usar')))
                      : FilledButton.tonal(
                          onPressed: store.coins >= skin.price
                              ? () async {
                                  await store.buySkin(skin.id, skin.price);
                                }
                              : null,
                          child: Text('${skin.price} 🪙'),
                        ),
                );
              }),
              const Divider(height: 24),
              Text('Acessórios',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              _ShopResetTile(
                label: 'Sem acessório',
                inUse: store.equippedItem == 'default',
                onUse: () => store.equipItem('default'),
                leading: CircleAvatar(
                    backgroundColor: softPink,
                    child: Icon(Icons.block, color: deepPink)),
              ),
              ...goods.map((item) {
                final owned = store.ownedItems.contains(item.id);
                final equipped = store.equippedItem == item.id;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                      backgroundColor: softPink,
                      child: Icon(item.icon, color: deepPink)),
                  title: Text(item.title,
                      style:
                          TextStyle(color: ink, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      owned
                          ? (equipped ? 'Em uso' : 'Já adquirido')
                          : '${item.detail} · ${item.price} moedas',
                      style: TextStyle(color: muted, fontSize: 11)),
                  trailing: owned
                      ? (equipped
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : TextButton(
                              onPressed: () => store.equipItem(item.id),
                              child: const Text('Usar')))
                      : FilledButton.tonal(
                          onPressed: store.coins >= item.price
                              ? () async {
                                  await store.buyItem(item.id, item.price);
                                }
                              : null,
                          child: Text('${item.price} 🪙')),
                );
              }),
              const SizedBox(height: 8),
              Text(
                  'Ganhe 5 moedas ao marcar uma dose como tomada. Se desfizer a marcação, as moedas são devolvidas.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))
        ],
      ),
    ),
  );
}

class _ShopResetTile extends StatelessWidget {
  const _ShopResetTile({
    required this.label,
    required this.inUse,
    required this.onUse,
    required this.leading,
  });

  final String label;
  final bool inUse;
  final VoidCallback onUse;
  final Widget leading;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: leading,
        title: Text(label,
            style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
        subtitle: Text(inUse ? 'Em uso' : 'Grátis',
            style: TextStyle(color: muted, fontSize: 11)),
        trailing: inUse
            ? const Icon(Icons.check_circle, color: Colors.green)
            : TextButton(onPressed: onUse, child: const Text('Usar')),
      );
}
