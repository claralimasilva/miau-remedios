part of '../main.dart';

// Loja do gatinho: raças, temáticas e acessórios, com prévia antes da compra.
// Tudo funciona offline: o catálogo e as imagens vêm do próprio app.

const _shopAnimation = Duration(milliseconds: 200);

Future<void> openCoinShop(BuildContext context) async {
  await showMiauDialog<void>(
    context: context,
    builder: (ctx) => AnimatedBuilder(
      animation: store,
      builder: (ctx, _) => Dialog(
        backgroundColor: blush,
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxWidth: 440, maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
          child: const CoinShopContent(),
        ),
      ),
    ),
  );
}

bool _shopOwns(MascotProduct product) {
  if (product.id == mascotDefaultId) return true;
  return product.isAccessory
      ? store.ownedItems.contains(product.id)
      : store.ownedSkins.contains(product.id);
}

String get _shopSkin => displayableSkin(store.equippedSkin, store.ownedSkins);
String get _equippedShopAccessory =>
    displayableAccessory(store.equippedItem, store.ownedItems);
String get _shopAccessory =>
    resolveMascotLook(_shopSkin, _equippedShopAccessory).accessory;

/// Conteúdo da loja (cabeçalho, seções e rodapé), separado do diálogo para
/// poder ser testado. Reconstrói sozinho quando o [store] muda.
class CoinShopContent extends StatelessWidget {
  const CoinShopContent({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final skin = _shopSkin;
    final accessory = _shopAccessory;
    List<MascotProduct> group(MascotGroup g) =>
        mascotSkins.where((p) => p.group == g).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 6),
          child: Row(children: [
            Icon(Icons.storefront, color: pink),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Loja do gatinho',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 20)),
            ),
            Flexible(child: _CoinBadge(coins: store.coins)),
          ]),
        ),
        Flexible(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            children: [
              _CurrentLook(skin: skin, accessory: accessory),
              if (accessory != _equippedShopAccessory)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    'O acessório equipado está guardado enquanto não combina '
                    'com este gato. Você pode removê-lo ou trocar de aparência.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              const _ShopSectionTitle(
                  title: 'Raças',
                  subtitle: 'Uma aparência por vez. Compre e equipe para '
                      'trocar o visual do seu gatinho.'),
              _ShopGrid(children: [
                _ShopResetTile(
                  key: const ValueKey('shop-reset-skin'),
                  label: 'Gato padrão',
                  inUse: skin == mascotDefaultId,
                  onUse: () => store.equipSkin(mascotDefaultId),
                  leading: const CatFace(
                      size: 100,
                      skinId: mascotDefaultId,
                      accessoryId: mascotDefaultId),
                ),
                for (final product in group(MascotGroup.breed))
                  _ShopProductCard(product: product),
              ]),
              const _ShopSectionTitle(
                  title: 'Temáticas',
                  subtitle: 'Visuais especiais, só para enfeitar. Ocupam o '
                      'mesmo lugar das raças.'),
              _ShopGrid(children: [
                for (final product in group(MascotGroup.themed))
                  _ShopProductCard(product: product),
              ]),
              const _ShopSectionTitle(
                  title: 'Acessórios',
                  subtitle: 'Um por vez, por cima do gatinho.'),
              _ShopGrid(children: [
                _ShopResetTile(
                  key: const ValueKey('shop-reset-accessory'),
                  label: 'Sem acessório',
                  inUse: _equippedShopAccessory == mascotDefaultId,
                  onUse: () => store.equipItem(mascotDefaultId),
                  leading: SizedBox(
                    width: 100,
                    height: 100,
                    child: Icon(Icons.block, color: deepPink, size: 40),
                  ),
                ),
                for (final product in mascotAccessories)
                  _ShopProductCard(product: product),
              ]),
              const SizedBox(height: 14),
              Text(
                  'Ganhe 5 moedas ao marcar uma dose como tomada. Se desfizer '
                  'a marcação, as moedas são devolvidas.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fechar')),
          ),
        ),
      ],
    );
  }
}

class _CoinBadge extends StatelessWidget {
  const _CoinBadge({required this.coins});
  final int coins;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Você tem $coins moedas',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
              color: softPink, borderRadius: BorderRadius.circular(999)),
          child: AnimatedSwitcher(
            duration: _shopAnimation,
            transitionBuilder: (child, animation) =>
                ScaleTransition(scale: animation, child: child),
            child: Text('$coins 🪙',
                key: ValueKey(coins),
                style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
          ),
        ),
      );
}

String _lookDescription(String skin, String accessory) {
  final skinTitle = mascotSkinById(skin)?.title ?? 'Gato padrão';
  final item = mascotAccessoryById(accessory);
  return item == null ? skinTitle : '$skinTitle com ${item.title}';
}

class _CurrentLook extends StatelessWidget {
  const _CurrentLook({required this.skin, required this.accessory});
  final String skin;
  final String accessory;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          AnimatedSwitcher(
            duration: _shopAnimation,
            transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: animation, child: child)),
            child: CatFace(
                key: ValueKey('$skin+$accessory'),
                size: 96,
                skinId: skin,
                accessoryId: accessory),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Em uso agora',
                    style: TextStyle(color: muted, fontSize: 12)),
                const SizedBox(height: 2),
                Text(_lookDescription(skin, accessory),
                    style: TextStyle(
                        color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text('Toque em um item para ver a prévia antes de comprar.',
                    style: TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
        ]),
      );
}

class _ShopSectionTitle extends StatelessWidget {
  const _ShopSectionTitle({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title,
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 17)),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(color: muted, fontSize: 12)),
          ],
        ),
      );
}

class _ShopGrid extends StatelessWidget {
  const _ShopGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const gap = 10.0;
          final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
          final width = constraints.maxWidth < 280 || largeText
              ? constraints.maxWidth
              : (constraints.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final child in children) SizedBox(width: width, child: child)
            ],
          );
        },
      );
}

/// Cartão arredondado com leve animação ao tocar.
class _ShopCard extends StatefulWidget {
  const _ShopCard({
    required this.image,
    required this.title,
    required this.status,
    required this.highlighted,
    required this.onTap,
    required this.semanticsLabel,
  });

  final Widget image;
  final String title;
  final Widget status;
  final bool highlighted;
  final VoidCallback? onTap;
  final String semanticsLabel;

  @override
  State<_ShopCard> createState() => _ShopCardState();
}

class _ShopCardState extends State<_ShopCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: widget.onTap != null,
        label: widget.semanticsLabel,
        excludeSemantics: true,
        child: AnimatedScale(
          scale: _pressed ? 0.95 : 1,
          duration: _shopAnimation,
          curve: Curves.easeOut,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: _shopAnimation,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                    color: widget.highlighted ? pink : softPink,
                    width: widget.highlighted ? 2 : 1),
              ),
              child: Column(children: [
                Container(
                  height: 112,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: blush, borderRadius: BorderRadius.circular(16)),
                  child: widget.image,
                ),
                const SizedBox(height: 8),
                Text(widget.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                AnimatedSwitcher(
                    duration: _shopAnimation, child: widget.status),
              ]),
            ),
          ),
        ),
      );
}

enum _ShopState { inUse, owned, unavailable, forSale }

_ShopState _stateOf(MascotProduct product) {
  final inUse = product.isAccessory
      ? _shopAccessory == product.id
      : _shopSkin == product.id;
  if (inUse) return _ShopState.inUse;
  if (product.isAccessory && !isAccessoryAvailable(_shopSkin, product.id)) {
    return _ShopState.unavailable;
  }
  return _shopOwns(product) ? _ShopState.owned : _ShopState.forSale;
}

class _ShopStatus extends StatelessWidget {
  const _ShopStatus(this.state, {this.price = 0});
  final _ShopState state;
  final int price;

  @override
  Widget build(BuildContext context) {
    final (text, icon, background, foreground) = switch (state) {
      _ShopState.inUse => ('Em uso', Icons.check_circle, deepPink, blush),
      _ShopState.owned => ('Adquirido', Icons.inventory_2, softPink, deepPink),
      _ShopState.unavailable => (
          'Indisponível',
          Icons.block,
          disabledSurface,
          muted
        ),
      _ShopState.forSale => (
          '$price 🪙',
          null,
          store.coins >= price ? softPink : disabledSurface,
          store.coins >= price ? deepPink : muted
        ),
    };
    return Container(
      key: ValueKey('$state$price'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(999)),
      child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            if (icon != null) Icon(icon, size: 14, color: foreground),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                    fontSize: 12)),
          ]),
    );
  }
}

String _stateLabel(_ShopState state, int price) => switch (state) {
      _ShopState.inUse => 'em uso',
      _ShopState.owned => 'adquirido',
      _ShopState.unavailable => 'indisponível para este gato',
      _ShopState.forSale => '$price moedas',
    };

class _ShopProductCard extends StatelessWidget {
  const _ShopProductCard({required this.product});
  final MascotProduct product;

  @override
  Widget build(BuildContext context) {
    final state = _stateOf(product);
    return _ShopCard(
      image: product.isAccessory
          ? MascotImage(product.asset, size: 100)
          : CatFace(
              size: 100, skinId: product.id, accessoryId: mascotDefaultId),
      title: product.title,
      status: _ShopStatus(state, price: product.price),
      highlighted: state == _ShopState.inUse,
      onTap: () => showShopPreview(context, product),
      semanticsLabel:
          '${product.title}, ${_stateLabel(state, product.price)}. Ver prévia',
    );
  }
}

/// "Gato padrão" e "Sem acessório": grátis, trocam na hora.
class _ShopResetTile extends StatelessWidget {
  const _ShopResetTile({
    super.key,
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
  Widget build(BuildContext context) => _ShopCard(
        image: leading,
        title: label,
        status: inUse
            ? const _ShopStatus(_ShopState.inUse)
            : Container(
                key: const ValueKey('free'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: softPink, borderRadius: BorderRadius.circular(999)),
                child: Text('Grátis · Usar',
                    style: TextStyle(
                        color: deepPink,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
              ),
        highlighted: inUse,
        onTap: inUse ? null : onUse,
        semanticsLabel: inUse ? '$label, em uso' : '$label, grátis. Usar',
      );
}

/// Prévia da combinação (aparência atual e com o item) antes de comprar ou
/// equipar.
Future<void> showShopPreview(BuildContext context, MascotProduct product) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: blush,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => AnimatedBuilder(
        animation: store,
        builder: (ctx, _) => ShopPreview(product: product),
      ),
    );

class ShopPreview extends StatelessWidget {
  const ShopPreview({super.key, required this.product});
  final MascotProduct product;

  @override
  Widget build(BuildContext context) {
    final skin = _shopSkin;
    final accessory = _shopAccessory;
    final candidateSkin = product.isAccessory ? skin : product.id;
    final candidateAccessory =
        product.isAccessory ? product.id : _equippedShopAccessory;
    final candidate = resolveMascotLook(candidateSkin, candidateAccessory);
    final state = _stateOf(product);
    final missing = product.price - store.coins;
    final hiddenAccessory = !product.isAccessory &&
        candidateAccessory != mascotDefaultId &&
        candidate.accessory == mascotDefaultId;

    Future<void> act() async {
      final navigator = Navigator.of(context);
      if (state == _ShopState.owned) {
        product.isAccessory
            ? await store.equipItem(product.id)
            : await store.equipSkin(product.id);
      } else if (product.isAccessory) {
        await store.buyItem(product.id, product.price);
      } else {
        await store.buySkin(product.id, product.price);
      }
      if (navigator.mounted) navigator.pop();
    }

    final (label, enabled) = switch (state) {
      _ShopState.inUse => ('Em uso', false),
      _ShopState.unavailable => ('Indisponível para este gato', false),
      _ShopState.owned => ('Usar', true),
      _ShopState.forSale => (
          'Comprar por ${product.price} moedas',
          missing <= 0
        ),
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(product.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: ink, fontWeight: FontWeight.w800, fontSize: 20)),
            const SizedBox(height: 4),
            Text(product.detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: _PreviewColumn(
                    caption: 'Agora',
                    child: CatFace(
                        size: 104, skinId: skin, accessoryId: accessory),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 60),
                  child: Icon(Icons.arrow_forward_rounded, color: pink),
                ),
                Flexible(
                  child: _PreviewColumn(
                    caption: 'Prévia',
                    highlighted: true,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.85, end: 1),
                      duration: _shopAnimation,
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: CatFace(
                          size: 150,
                          skinId: candidate.skin,
                          accessoryId: candidate.accessory),
                    ),
                  ),
                ),
              ],
            ),
            if (hiddenAccessory) ...[
              const SizedBox(height: 10),
              Text(
                  '${mascotAccessoryById(candidateAccessory)!.title} não combina com '
                  'este gato e fica guardado até você trocar de novo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
            if (state == _ShopState.unavailable) ...[
              const SizedBox(height: 10),
              Text(
                  'Este acessório não combina com '
                  '${mascotSkinById(skin)!.title}. Troque de gato para usar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            Text('Você tem ${store.coins} moedas',
                textAlign: TextAlign.center,
                style: TextStyle(color: pink, fontWeight: FontWeight.w800)),
            if (state == _ShopState.forSale && missing > 0) ...[
              const SizedBox(height: 4),
              Text(
                  'Faltam $missing moedas. Marque doses como tomadas para '
                  'ganhar mais.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: _shopAnimation,
              child: FilledButton(
                key: ValueKey(label),
                style: FilledButton.styleFrom(
                    backgroundColor: deepPink,
                    foregroundColor: blush,
                    disabledBackgroundColor: disabledSurface,
                    disabledForegroundColor: muted,
                    minimumSize: const Size.fromHeight(48)),
                onPressed: enabled ? act : null,
                child: Text(label),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewColumn extends StatelessWidget {
  const _PreviewColumn(
      {required this.caption, required this.child, this.highlighted = false});
  final String caption;
  final Widget child;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  color: highlighted ? pink : softPink,
                  width: highlighted ? 2 : 1),
            ),
            child: FittedBox(fit: BoxFit.scaleDown, child: child),
          ),
          const SizedBox(height: 6),
          Text(caption,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: highlighted ? deepPink : muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 12)),
        ],
      );
}
