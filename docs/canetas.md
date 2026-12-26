# Aba Canetas

Diário local para quem usa canetas injetáveis (semaglutida, liraglutida, tirzepatida). O app **registra o que a pessoa informa**: não calcula doses, não propõe escalonamento, não compara canetas e não sugere mudança de tratamento.

## O que a aba faz

- **Catálogo** de canetas com registro ativo na Anvisa, agrupado por indicação: controle de peso (bula lida), controle de peso (a confirmar), diabetes tipo 2 e indicação não identificada. Cada produto mostra nome, princípio ativo, apresentação, concentração, registro, fonte e data de consulta, além do botão **Ver bula oficial**.
- **Cadastro personalizado** para qualquer caneta fora do catálogo.
- **Aplicações realizadas**: dose prescrita (informada pela pessoa), data, hora e local.
- **Sintomas** (intensidade 1 a 5), **peso e medidas** e **estoque**.
- **Histórico, gráfico de peso e relatório** (CSV e PDF) para acompanhamento médico.
- **Estimativa teórica de exposição relativa**, só quando a bula oficial traz meia-vida e tempo até o pico.

## Fontes e como o catálogo é gerado

`scripts/gerar_catalogo_canetas.py` cruza os dados abertos da Anvisa (registros ativos) com a lista CMED (apresentações) e gera `lib/pens/pen_catalog_data.dart` e `docs/canetas-catalogo.md` (fonte por apresentação). Uso:

```
python3 scripts/gerar_catalogo_canetas.py --cmed <lista_pmc.xlsx> --dados <DADOS_ABERTOS_MEDICAMENTOS.csv> --consulta 25/12/2026
```

O script aborta se aparecer um registro novo ainda sem classificação, para que nada entre no catálogo sem revisão. Consulta feita em **25/12/2026**.

Níveis de evidência da indicação:

| Nível | Significado |
|---|---|
| Bula lida | PDF da bula profissional do fabricante lido; a seção Indicações é a fonte. Só estes aparecem como "controle de peso (bula lida)". |
| Imprensa | Reportagem que cita a Anvisa. Aparece como "a confirmar no Bulário". |
| Sem fonte | Indicação não identificada; nunca é apresentada como emagrecedor. |

**Gate do catálogo:** só produtos com a bula oficial lida permitem escolher uma apresentação. Os demais continuam listados como "Não verificada", sem o botão "Usar"; o cadastro personalizado segue disponível. Canetas já salvas no diário e a estimativa não mudam.

Bulas lidas: Wegovy (EU-PI 12/2025 e FDA 19/03/2026), Poviztra (bula Wegovy 04/05/2026), Saxenda (CCDS v10.0 e EU-PI 22/11/2024), Mounjaro (aprovada em 22/04/2026), Ozempic (EU-PI 12/2025), Extensior (bula Ozempic 17/04/2026) e Victoza (EU-PI 22/11/2024).

## Limitações

- **O Bulário não pôde ser consultado produto a produto**: a API da Anvisa bloqueia acesso automatizado (HTTP 403). A pessoa deve conferir cada bula pelo botão "Ver bula oficial".
- Indicações de produtos sem bula lida vêm de reportagens e estão marcadas como "a confirmar". Liraclick, Yluméc, Loryvia, os genéricos de semaglutida e liraglutida e o Mounjaro Multidose ficam sem classificação (fontes inexistentes ou conflitantes).
- Registros recentes sem apresentação na CMED aparecem sem apresentações; use o cadastro personalizado.
- **Estimativa teórica**: modelo de um compartimento com absorção de primeira ordem, a partir de meia-vida e tempo até o pico da bula. É exposição **relativa** (pico da maior dose registrada = 1), nunca concentração medida. Não há curva para Wegovy e Poviztra (a bula lida não traz tempo até o pico), canetas personalizadas, Mounjaro Multidose, unidades de dose misturadas ou sem aplicações. A estimativa não entra no relatório.
- O diário usa a chave própria `pen_diary_v1` no aparelho e **não entra no backup/sincronização atual**; o relatório é o caminho de portabilidade. Dados já existentes não são tocados. Se o diário estiver ilegível, o app preserva o original e bloqueia novos registros.
