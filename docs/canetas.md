# Aba Canetas

Diário local para quem usa canetas injetáveis (semaglutida, liraglutida, tirzepatida). O app **registra o que a pessoa informa**: não calcula doses, não propõe escalonamento, não compara canetas e não sugere mudança de tratamento.

## O que a aba faz

- **Catálogo** de canetas com registro ativo na Anvisa, agrupado por indicação: controle de peso (bula lida), controle de peso (a confirmar), diabetes tipo 2 (bula lida), diabetes tipo 2 (a confirmar) e indicação não identificada. Cada produto mostra nome, princípio ativo, apresentação, concentração, registro, fonte e data de consulta, além do botão **Ver bula oficial**.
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

**Gate do catálogo:** só pode ser escolhida a apresentação cujo par de IDs de produto e apresentação tenha evidência individual documentada da bula oficial. A allowlist está vazia: nenhum par foi comprovado nesta revisão. Todas as apresentações ficam visíveis, sinalizadas como não verificadas e sem o botão "Usar"; indicações de imprensa ficam como "a confirmar". O cadastro personalizado segue disponível, sem estimativa automática. A resolução dos registros históricos e o gráfico existente não mudam. Lançamento da aba permanece bloqueado até comprovação individual e revisão.

Bulas lidas: Wegovy (EU-PI 12/2025 e FDA 19/03/2026), Poviztra (bula Wegovy 04/05/2026), Saxenda (CCDS v10.0 e EU-PI 22/11/2024), Mounjaro (aprovada em 22/04/2026), Ozempic (EU-PI 12/2025), Extensior (bula Ozempic 17/04/2026) e Victoza (EU-PI 22/11/2024).

## Alcance da conferência por apresentação

As sete bulas profissionais documentadas são fontes de indicação e farmacocinética **por produto**. A lista de apresentações (34 códigos CMED: Mounjaro 12, Poviztra 5, Saxenda 3, Wegovy 5, Extensior 4, Ozempic 4 e Victoza 1) identifica os registros conforme o cruzamento documentado no catálogo. A coluna Fonte de cada apresentação registra CMED de 24/12/2026, não uma bula individual. Não existe nesta revisão um vínculo de cada código CMED à versão individual da bula no Bulário. Em especial, as bulas documentadas de Extensior e Ozempic são de 3 mL; os códigos de 1,5 mL (1176600430016/1176600430032 e 1176600360042/1176600360069) não têm bula individual comprovada por estes links. Não se afirma que essas apresentações estejam inválidas, apenas que a evidência de bula individual não está demonstrada. Mesmo as outras 30 apresentações desses sete produtos não têm correspondência individual documentada neste material; nenhuma é liberada. Para incluir pares na allowlist, é necessário registrar fonte oficial, versão/data, identidade e apresentação exata, inclusive concentração e volume/embalagem, e revisar a correspondência ao código individual. A seleção futura não valida dose, indicação individual, equivalência, prescrição ou disponibilidade atual. Confira a embalagem e a bula correspondente no Bulário.

## Limitações

- **O Bulário não pôde ser consultado produto a produto**: a API da Anvisa bloqueia acesso automatizado (HTTP 403). A pessoa deve conferir cada bula pelo botão "Ver bula oficial".
- Indicações de produtos sem bula lida vêm de reportagens e estão marcadas como "a confirmar". Liraclick, Yluméc, Loryvia, os genéricos de semaglutida e liraglutida e o Mounjaro Multidose ficam sem classificação (fontes inexistentes ou conflitantes).
- Registros recentes sem apresentação na CMED aparecem sem apresentações; use o cadastro personalizado.
- **Estimativa teórica**: modelo de um compartimento com absorção de primeira ordem, a partir de meia-vida e tempo até o pico da bula. É exposição **relativa** (pico da maior dose registrada = 1), nunca concentração medida. Não há curva para Wegovy e Poviztra (a bula lida não traz tempo até o pico), canetas personalizadas, Mounjaro Multidose, unidades de dose misturadas ou sem aplicações. A estimativa não entra no relatório.
- O diário usa a chave própria `pen_diary_v1` no aparelho e **não entra no backup/sincronização atual**; o relatório é o caminho de portabilidade. Dados já existentes não são tocados. Se o diário estiver ilegível, o app preserva o original e bloqueia novos registros.
