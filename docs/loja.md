# Loja do gatinho

## Catálogo (preços em moedas)

| Grupo | ID | Nome na loja | Preço |
|---|---|---|---|
| Padrão | `default` | Gato padrão | grátis |
| Raças | `siamese`, `persian`, `maine_coon`, `ragdoll`, `bengal`, `scottish_fold`, `bombay` | Siamês, Persa, Maine Coon, Ragdoll, Bengal, Scottish Fold, Bombay | 60, 80, 100, 120, 140, 160, 180 |
| Temáticas | `injection`, `calendar`, `sleepy` | Hora da injeção, Agenda em dia, Soninho | 100 cada |
| Acessórios | `pink_bow`, `starry_theme` | Laço rosa, Brilho das estrelas | 25, 80 |

- Raças e temáticas ocupam o mesmo lugar (uma aparência por vez). Um acessório por vez aparece por cima. As temáticas são só visuais.
- "Gato padrão" e "Sem acessório" são gratuitos e trocam na hora; as compras continuam guardadas.
- Ganha-se 5 moedas por dose prevista marcada como tomada. Uso eventual não rende moedas. Desfazer a marcação devolve as moedas.
- A coroa de flores foi retirada do catálogo e da exibição. Compras antigas continuam registradas; se estava equipada, o gato aparece sem acessório. O saldo não é alterado automaticamente.
- Tudo funciona offline.
- Um ID desconhecido em dados restaurados (por exemplo, de uma versão futura) é exibido como padrão, sem apagar a compra.

## Imagens

- Os originais ficam intactos em `assets/images/` e não entram no APK.
- `scripts/gerar_imagens.py` (Pillow, `python3 -I scripts/gerar_imagens.py`) gera as cópias derivadas em `assets/miau/`: WebP de 768 px, cerca de 1 MB no total. Também gera o ícone adaptativo em `android-res/` e o gato do widget.
- Na cópia de `starry_theme`, a névoa quase transparente foi removida, porque aparecia no modo escuro.
- A posição e a escala de cada acessório por aparência ficam em uma tabela em `lib/mascot/cat_painter.dart`. O laço rosa fica indisponível em Agenda em dia, pois a ilustração já possui laço. A compra e a seleção são preservadas; a loja informa quando o acessório não é desenhado. Ao voltar a uma aparência compatível, ele reaparece, salvo se o usuário o remover ou trocar.
- As folhas antigas ainda podem mostrar a coroa; gere novamente as imagens. A folha de conferência fica em `docs/loja/combinacoes-claro.png` e `docs/loja/combinacoes-escuro.png`. Para gerar de novo: `flutter test --run-skipped --tags sheet test/mascot_sheet_test.dart`.

## Tamanho do APK

O APK universal de release passou de 59,6 MB para 62,3 MB: +1,05 MB de imagens WebP, cerca de +1,1 MB de código Dart novo nas três arquiteturas e o restante em ícones e bibliotecas. Registrar os PNGs originais teria somado cerca de 18 MB.
