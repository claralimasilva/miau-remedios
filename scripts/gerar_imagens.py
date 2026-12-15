#!/usr/bin/env python3
"""Gera as cópias derivadas das ilustrações do Miau Remédios.

Uso (na raiz do repositório):

    python3 -I scripts/gerar_imagens.py

Os originais em ``assets/images/`` nunca são alterados: o script só lê esses
arquivos e grava cópias redimensionadas, recortadas ou com limpeza de
transparência em:

* ``assets/miau/<nome>.webp``: gatos e acessórios usados pelo app Flutter.
* ``android-res/mipmap-*/``: ícone adaptativo (camada da frente) e ícones
  legados, copiados para ``android/app/src/main/res`` por
  ``scripts/configurar_android.sh``.
* ``android-res/values/ic_launcher_background.xml``: cor de fundo do ícone
  adaptativo, amostrada da borda do próprio ícone.
* ``android/app/src/main/res/drawable-nodpi/widget_cat.webp``: gatinho do
  widget da tela inicial.

Requer Pillow (testado com 12.x). A saída é determinística para a mesma
versão do Pillow.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

RAIZ = Path(__file__).resolve().parent.parent
ORIGINAIS = RAIZ / 'assets' / 'images'
SAIDA_APP = RAIZ / 'assets' / 'miau'
ANDROID_RES = RAIZ / 'android-res'
WIDGET_RES = RAIZ / 'android' / 'app' / 'src' / 'main' / 'res'

# O maior gato exibido no app tem 150 dp (prévia da loja). Em telas xxxhdpi
# (4x) isso dá 600 px; 768 px cobre esse caso com folga (até ~5x) sem
# desperdiçar espaço no APK. O app decodifica só o necessário via cacheWidth
# (tamanho x devicePixelRatio), então telas menores usam menos memória.
LADO_APP = 768
QUALIDADE_WEBP = 88

GATOS = [
    'cat_default',
    'cat_siamese',
    'cat_persian',
    'cat_maine_coon',
    'cat_ragdoll',
    'cat_bengal',
    'cat_scottish_fold',
    'cat_bombay',
    'cat_injection',
    'cat_calendar',
    'cat_sleepy',
]
ACESSORIOS = ['pink_bow', 'flower_crown', 'starry_theme']

# starry_theme tem uma névoa quase transparente (alfa 1-39 em ~42% dos
# pixels) e uma nuvem cinza-clara com alfa 40-79 acima do centro; no modo
# escuro as duas aparecem como um véu acinzentado. Na cópia derivada, só
# ficam os pixels do desenho (alfa >= LIMITE_DESENHO) e o antisserrilhado a
# até RAIO_BORDA px deles; todo o resto vira totalmente transparente.
LIMITE_DESENHO = 80
RAIO_BORDA = 2

# Ícone adaptativo: camadas de 108 dp; a máscara mostra no máximo os 72 dp
# centrais e a zona segura é um círculo de 66 dp. A arte (quadrado
# arredondado recortado) ocupa 74 dp: a touca e o frasco ficam dentro da zona
# segura e a borda da arte fica fora da área visível sob qualquer máscara.
ADAPTATIVO_DP = 108
VISIVEL_DP = 72
ARTE_DP = 74
DENSIDADES = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0}
LEGADO_DP = 48

# Recorte da cabeça do gato padrão (coordenadas do original 1254x1254) para o
# widget, onde o gato aparece com 32 dp e o corpo inteiro ficaria ilegível.
RECORTE_WIDGET = (265, 10, 1010, 755)
LADO_WIDGET = 192


def _salvar_webp(imagem: Image.Image, destino: Path, qualidade: int = QUALIDADE_WEBP) -> None:
    destino.parent.mkdir(parents=True, exist_ok=True)
    imagem.save(destino, format='WEBP', quality=qualidade, method=6, exact=False)


def _salvar_png(imagem: Image.Image, destino: Path) -> None:
    destino.parent.mkdir(parents=True, exist_ok=True)
    imagem.save(destino, format='PNG', optimize=True)


def _abrir(nome: str) -> Image.Image:
    with Image.open(ORIGINAIS / f'{nome}.png') as original:
        original.load()
        return original.copy()


def _limpar_nevoa(imagem: Image.Image) -> Image.Image:
    rgba = imagem.convert('RGBA')
    alfa = rgba.getchannel('A')
    desenho = alfa.point(lambda v: 255 if v >= LIMITE_DESENHO else 0)
    perto = desenho.filter(ImageFilter.MaxFilter(2 * RAIO_BORDA + 1))
    vazio = Image.new('RGBA', rgba.size, (0, 0, 0, 0))
    # Zera também a cor dos pixels removidos, para comprimir melhor.
    return Image.composite(rgba, vazio, perto)


def gerar_imagens_app() -> None:
    for nome in GATOS + ACESSORIOS:
        imagem = _abrir(nome).convert('RGBA')
        if nome == 'starry_theme':
            imagem = _limpar_nevoa(imagem)
        # Todos os originais têm a mesma tela de 1254x1254. Mantemos a tela
        # inteira (sem recorte) para que a tabela de posições dos acessórios
        # use o mesmo sistema de coordenadas para todas as skins.
        imagem = imagem.resize((LADO_APP, LADO_APP), Image.LANCZOS)
        _salvar_webp(imagem, SAIDA_APP / f'{nome}.webp')


def _mascara_icone(icone: Image.Image) -> Image.Image:
    """Máscara do quadrado arredondado, sem a margem branca nem a franja."""
    branco = Image.new('RGB', icone.size, (255, 255, 255))
    diferenca = ImageChops.difference(icone, branco).convert('L')
    mascara = diferenca.point(lambda v: 255 if v > 24 else 0)
    # A margem é o branco ligado às bordas da imagem; o branco interno (touca,
    # jaleco) continua dentro da arte.
    ImageDraw.floodfill(mascara, (0, 0), 128)
    mascara = mascara.point(lambda v: 0 if v == 128 else 255)
    # Encolhe alguns pixels para remover a franja clara do antisserrilhado e
    # suaviza a borda.
    mascara = _erodir(mascara, 4)
    return mascara.filter(ImageFilter.GaussianBlur(1.2))


def _erodir(mascara: Image.Image, raio: int) -> Image.Image:
    """Erosão binária com núcleo quadrado de lado 2*raio+1 (via BoxBlur)."""
    media = mascara.filter(ImageFilter.BoxBlur(raio))
    return media.point(lambda v: 255 if v >= 254 else 0)


def _cor_de_fundo(icone: Image.Image, mascara: Image.Image) -> tuple[int, int, int]:
    """Mediana da faixa rosa logo dentro da borda do quadrado arredondado."""
    dura = mascara.point(lambda v: 255 if v > 250 else 0)
    externa = _erodir(dura, 5)
    interna = _erodir(dura, 20)
    faixa = ImageChops.subtract(externa, interna)
    mediana = ImageStat.Stat(icone, mask=faixa).median
    return (mediana[0], mediana[1], mediana[2])


def _mascara_arredondada(lado: int, raio: float) -> Image.Image:
    escala = 4
    grande = Image.new('L', (lado * escala, lado * escala), 0)
    ImageDraw.Draw(grande).rounded_rectangle(
        (0, 0, lado * escala - 1, lado * escala - 1), radius=raio * escala, fill=255)
    return grande.resize((lado, lado), Image.LANCZOS)


def _mascara_circular(lado: int) -> Image.Image:
    escala = 4
    grande = Image.new('L', (lado * escala, lado * escala), 0)
    ImageDraw.Draw(grande).ellipse((0, 0, lado * escala - 1, lado * escala - 1), fill=255)
    return grande.resize((lado, lado), Image.LANCZOS)


def gerar_icone() -> None:
    icone = _abrir('app_icon').convert('RGB')
    mascara = _mascara_icone(icone)
    caixa = mascara.point(lambda v: 255 if v > 0 else 0).getbbox()
    if caixa is None:
        raise SystemExit('Não encontrei o quadrado arredondado em app_icon.png')
    fundo = _cor_de_fundo(icone, mascara)
    arte = icone.convert('RGBA')
    arte.putalpha(mascara)
    arte = arte.crop(caixa)
    # Garante uma arte quadrada (a caixa pode ter 1-2 px de diferença).
    lado_arte = max(arte.size)
    quadrada = Image.new('RGBA', (lado_arte, lado_arte), (0, 0, 0, 0))
    quadrada.paste(arte, ((lado_arte - arte.width) // 2, (lado_arte - arte.height) // 2))

    hex_fundo = '#{:02X}{:02X}{:02X}'.format(*fundo)
    valores = ANDROID_RES / 'values' / 'ic_launcher_background.xml'
    valores.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<!-- Gerado por scripts/gerar_imagens.py: cor amostrada da borda de\n'
        '     assets/images/app_icon.png. -->\n'
        '<resources>\n'
        f'    <color name="ic_launcher_background">{hex_fundo}</color>\n'
        '</resources>\n',
        encoding='utf-8',
    )

    for densidade, fator in DENSIDADES.items():
        lado = round(ADAPTATIVO_DP * fator)
        lado_arte_px = round(ARTE_DP * fator)
        frente = Image.new('RGBA', (lado, lado), (0, 0, 0, 0))
        reduzida = quadrada.resize((lado_arte_px, lado_arte_px), Image.LANCZOS)
        deslocamento = (lado - lado_arte_px) // 2
        frente.alpha_composite(reduzida, (deslocamento, deslocamento))
        pasta = ANDROID_RES / f'mipmap-{densidade}'
        _salvar_png(frente, pasta / 'ic_launcher_foreground.png')

        # Ícones legados (Android 7.1 e anteriores): a mesma composição das
        # camadas, recortada na área visível de 72 dp.
        composto = Image.new('RGBA', (lado, lado), fundo + (255,))
        composto.alpha_composite(frente)
        visivel = round(VISIVEL_DP * fator)
        inicio = (lado - visivel) // 2
        composto = composto.crop((inicio, inicio, inicio + visivel, inicio + visivel))
        lado_legado = round(LEGADO_DP * fator)
        composto = composto.resize((lado_legado, lado_legado), Image.LANCZOS)
        quadrado = composto.copy()
        quadrado.putalpha(_mascara_arredondada(lado_legado, lado_legado * 0.2))
        _salvar_png(quadrado, pasta / 'ic_launcher.png')
        redondo = composto.copy()
        redondo.putalpha(_mascara_circular(lado_legado))
        _salvar_png(redondo, pasta / 'ic_launcher_round.png')


def gerar_gato_widget() -> None:
    gato = _abrir('cat_default').convert('RGBA').crop(RECORTE_WIDGET)
    gato = gato.resize((LADO_WIDGET, LADO_WIDGET), Image.LANCZOS)
    _salvar_webp(gato, WIDGET_RES / 'drawable-nodpi' / 'widget_cat.webp', qualidade=90)


def main() -> int:
    gerar_imagens_app()
    gerar_icone()
    gerar_gato_widget()
    print('Imagens derivadas geradas em assets/miau, android-res e drawable-nodpi.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
