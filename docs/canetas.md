# Aba Canetas

Diário local para quem usa canetas injetáveis (semaglutida, liraglutida, tirzepatida). O app **registra o que a pessoa informa**: não calcula doses, não propõe escalonamento, não compara canetas e não sugere mudança de tratamento.

## O que a aba faz

- **Catálogo** de canetas com registro ativo na Anvisa, agrupado por indicação: controle de peso (bula lida), controle de peso (a confirmar), diabetes tipo 2 (bula lida), diabetes tipo 2 (a confirmar) e indicação não identificada. Cada produto mostra nome, princípio ativo, apresentação, concentração, registro, fonte e data de consulta, além do botão **Ver bula oficial**.
- **Cadastro personalizado** para qualquer caneta fora do catálogo.
- **Aplicações realizadas**: dose prescrita (informada pela pessoa), data, hora e local.
- **Sintomas** (intensidade 1 a 5), **peso e medidas** e **estoque**.
- **Histórico, gráfico de peso e relatório** (CSV e PDF) para acompanhamento médico.
- **Curva ilustrativa relativa** de exemplo genérico independente das aplicações do diário, apenas para apresentação com correspondência documentada. Quando falta o tempo até o pico mas a meia-vida é documentada, ilustra somente o decaimento matemático a partir de um ponto hipotético.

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

**Gate do catálogo:** só pode ser escolhida a apresentação cujo par de IDs de produto e apresentação tenha evidência individual documentada da bula oficial. A allowlist contém apenas doze pares com correspondência comercial documentada abaixo. As restantes continuam visíveis, sinalizadas como não verificadas e sem o botão "Usar"; indicações de imprensa ficam como "a confirmar". O cadastro personalizado segue disponível, sem estimativa automática. A resolução dos registros históricos não muda. A simulação individual continua desativada; a curva genérica é apenas educativa.

Bulas lidas: Wegovy (EU-PI 12/2025 e FDA 19/03/2026), Poviztra (bula Wegovy 04/05/2026), Saxenda (CCDS v10.0 e EU-PI 22/11/2024), Mounjaro (aprovada em 22/04/2026), Ozempic (EU-PI 12/2025), Extensior (bula Ozempic 17/04/2026) e Victoza (EU-PI 22/11/2024).

## Alcance da conferência por apresentação

As sete bulas profissionais documentadas são fontes de indicação e farmacocinética **por produto**. A lista de apresentações (34 códigos CMED: Mounjaro 12, Poviztra 5, Saxenda 3, Wegovy 5, Extensior 4, Ozempic 4 e Victoza 1) identifica os registros conforme o cruzamento documentado no catálogo. A coluna Fonte de cada apresentação registra CMED de 24/12/2026, não uma bula individual. Não existe nesta revisão um vínculo de cada código CMED à versão individual da bula no Bulário. Em especial, as bulas documentadas de Extensior e Ozempic são de 3 mL; os códigos de 1,5 mL (1176600430016/1176600430032 e 1176600360042/1176600360069) não têm bula individual comprovada por estes links. Não se afirma que essas apresentações estejam inválidas, apenas que a evidência de bula individual não está demonstrada. Doze correspondências comerciais únicas foram verificadas abaixo; as outras 22 apresentações dos sete produtos e as demais do catálogo seguem bloqueadas. Para incluir pares na allowlist, é necessário registrar fonte oficial, versão/data, identidade e apresentação exata, inclusive concentração e volume/embalagem, e revisar a correspondência ao código individual. A seleção futura não valida dose, indicação individual, equivalência, prescrição ou disponibilidade atual. Confira a embalagem e a bula correspondente no Bulário.

### Correspondências comerciais verificadas em 25/12/2026

A conferência cruzou os registros CMED já documentados com duas bulas profissionais brasileiras no [índice oficial do fabricante](https://www.novonordisk.com.br/nossos-produtos/medicamentos.html): mesmo número de registro do produto, titular, nome, princípio ativo, solução injetável, concentração, volume por sistema preenchido e quantidade de sistemas/agulhas na embalagem. É uma correspondência comercial única, não uma consulta individual ao Bulário. As bulas não imprimem o código CMED de 13 dígitos nem especificam o material do recipiente (vidro/plástico); esses detalhes vêm da lista CMED e não são comprovados pelo PDF.

| Produto / ID CMED | Concentração e volume por sistema | Embalagem |
|---|---|---|
| Saxenda / 1176600320024 | 6 mg/mL, 3 mL | 3 sistemas |
| Wegovy / 1176600390022 | 0,68 mg/mL, 1,5 mL | 1 sistema + 4 agulhas NovoFine Plus |
| Wegovy / 1176600390049 | 1,34 mg/mL, 1,5 mL | 1 sistema + 4 agulhas NovoFine Plus |
| Wegovy / 1176600390065 | 1,34 mg/mL, 3 mL | 1 sistema + 4 agulhas NovoFine Plus |
| Wegovy / 1176600390081 | 2,27 mg/mL, 3 mL | 1 sistema + 4 agulhas NovoFine Plus |
| Wegovy / 1176600390103 | 3,2 mg/mL, 3 mL | 1 sistema + 4 agulhas NovoFine Plus |

- [Saxenda, bula profissional](https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Saxenda_Bula_Profissional1.pdf): CCDS 10.0 / EU-PI 22/11/2024, v.3, p. 1 (apresentação), p. 25 (registro 1.1766.0032, titular Novo Nordisk Farmacêutica do Brasil Ltda., aprovação Anvisa em 17/04/2026). As embalagens de 1 e 5 sistemas (1176600320016, 1176600320032) não aparecem nessa bula, portanto não são selecionáveis. O modelo de exposição já existente usa os parâmetros da seção de farmacocinética, p. 15–16 da mesma bula; conferidos sem alterar valores ou lógica.
- [Wegovy, bula profissional](https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Wegovy_Bula_Profissional.pdf): EU-PI 12/12/2025, EU-PI MASH 03/03/2025 e FDA 19/03/2026, v.1.0, p. 1 e 40 (apresentações/embalagem), p. 39 (registro 1.1766.0039, mesmo titular, aprovação Anvisa em 04/05/2026). Não há estimativa temporal de absorção sem Tmax; somente o decaimento genérico relativo de meia-vida, sem introduzir parâmetros.

### Correspondências Mounjaro conferidas em 29/12/2026

O [portal oficial da Lilly](https://www.lilly.com/br/medicamentos/disponiveis) vincula a [bula profissional brasileira de Mounjaro](https://delivery-p137454-e1438138.adobeaemcloud.com/adobe/assets/urn:aaid:aem:cff02b1c-6f55-4be3-aeca-bf901c5b6be2/renditions/original/as/MOUNJARO_IRMA_LIT_HCP_22APR26.pdf?assetname=MOUNJARO_IRMA_LIT_HCP_22APR26.pdf_NEW_TAB), CDS12FEV26, aprovada pela Anvisa em 22/04/2026. A p. 1 (Apresentações e Composição) descreve seis quantidades por caneta de uso único de 0,5 mL, quatro canetas por embalagem; a p. 53 (Dizeres legais) confirma registro 1.1260.0202 e titular Eli Lilly do Brasil Ltda. O cruzamento com os registros CMED já presentes na base usa identidade, quantidade por sistema de 0,5 mL, concentração e embalagem, sem inferir dose prescrita.

| ID CMED (registro 112600202) | Quantidade por caneta de 0,5 mL | Concentração CMED | Embalagem |
|---|---|---|---|
| 1126002020020 | 2,5 mg | 5 mg/mL | 4 canetas, uso único |
| 1126002020047 | 5 mg | 10 mg/mL | 4 canetas, uso único |
| 1126002020063 | 7,5 mg | 15 mg/mL | 4 canetas, uso único |
| 1126002020081 | 10 mg | 20 mg/mL | 4 canetas, uso único |
| 1126002020101 | 12,5 mg | 25 mg/mL | 4 canetas, uso único |
| 1126002020128 | 15 mg | 30 mg/mL | 4 canetas, uso único |

A bula não imprime código CMED individual. Correspondências de duas canetas (1126002020012, 1126002020039, 1126002020055, 1126002020071, 1126002020098, 1126002020111), Mounjaro Multidose e outras apresentações permanecem fora da allowlist. O catálogo apresenta o valor comercial por caneta e mantém a concentração original separadamente; não interpreta a concentração como dose, não recomenda posologia e não altera parâmetros farmacocinéticos. Cadastro manual pode aproveitar texto da CMED como rascunho editável, sem vínculo de apresentação verificada.

## Limitações

- **O Bulário não pôde ser consultado produto a produto**: a API da Anvisa bloqueia acesso automatizado (HTTP 403). A pessoa deve conferir cada bula pelo botão "Ver bula oficial".
- Indicações de produtos sem bula lida vêm de reportagens e estão marcadas como "a confirmar". Liraclick, Yluméc, Loryvia, os genéricos de semaglutida e liraglutida e o Mounjaro Multidose ficam sem classificação (fontes inexistentes ou conflitantes).
- Registros recentes sem apresentação na CMED aparecem sem apresentações; use o cadastro personalizado.
- **Curva ilustrativa**: um exemplo matemático normalizado, iniciado em um instante abstrato, sem qualquer valor, dose, unidade ou horário do diário. Com meia-vida e tempo até pico documentados, mostra cenários identificados de uma unidade abstrata; quando falta Tmax, mostra apenas decaimento relativo após referência hipotética. Não é concentração real, intervalo de confiança, efeito individual ou orientação de dose/horário. A estimativa individual continua desativada até validação clínica documentada. Não há curva para cadastro personalizado ou apresentação não verificada. Não entra no relatório.
- O diário usa a chave própria `pen_diary_v1` no aparelho e **não entra no backup/sincronização atual**; o relatório é o caminho de portabilidade. Dados já existentes não são tocados. Se o diário estiver ilegível, o app preserva o original e bloqueia novos registros.
