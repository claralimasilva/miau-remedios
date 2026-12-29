#!/usr/bin/env python3
"""Gera lib/pens/pen_catalog_data.dart e docs/canetas-catalogo.md.

Entradas (baixe antes; os arquivos não entram no repositório):
  --cmed   lista_pmc_AAAAMMDD_*.xlsx  (CMED, https://www.gov.br/anvisa/pt-br/assuntos/medicamentos/cmed/precos)
  --dados  DADOS_ABERTOS_MEDICAMENTOS.csv (https://dados.anvisa.gov.br/dados/DADOS_ABERTOS_MEDICAMENTOS.csv)

Registro, situação, vencimento, empresa e apresentações vêm desses arquivos.
A indicação (diabetes tipo 2 / controle de peso) NÃO existe neles: vem de bula
lida (PDF do fabricante) ou de reportagem que cita a Anvisa, conforme
`PRODUTOS` abaixo. Nada é inferido pelo princípio ativo.

Uso: python3 -I scripts/gerar_catalogo_canetas.py --cmed X.xlsx --dados Y.csv \
        --consulta 2026-12-25
"""
import argparse
import csv
import re
import sys
import zipfile
from xml.etree import ElementTree as ET

NS = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'
SUBST = re.compile(r'SEMAGLUTIDA|LIRAGLUTIDA|TIRZEPATIDA', re.I)
# Só apresentações em caneta/sistema aplicador/seringa preenchida.
CANETA = re.compile(r'CAN APLIC|SIST APLIC|SER PREENC|CARP|CAR VD', re.I)
EXCLUI = re.compile(r'COM OR|\bFA VD|INSULINA|\bU/ML', re.I)

CMED_URL = ('https://www.gov.br/anvisa/pt-br/assuntos/medicamentos/cmed/precos')
DADOS_URL = 'https://dados.anvisa.gov.br/dados/DADOS_ABERTOS_MEDICAMENTOS.csv'
NN = 'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/'
LILLY = ('https://delivery-p137454-e1438138.adobeaemcloud.com/adobe/assets/'
         'urn:aaid:aem:cff02b1c-6f55-4be3-aeca-bf901c5b6be2/renditions/'
         'original/as/MOUNJARO_IRMA_LIT_HCP_22APR26.pdf')
AB = 'https://agenciabrasil.ebc.com.br/saude/noticia/'
JB = ('https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-'
      'canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/')
BAND = ('https://www.band.com.br/saude/anvisa-aprova-primeira-caneta-para-'
        'controle-de-peso-fabricada-no-brasil')
MODU = AB + '2026-11/anvisa-aprova-primeira-caneta-de-semaglutida-sintetica-para-emagrecer'
GENL = AB + '2026-09/anvisa-aprova-genericos-de-medicamentos-contra-diabetes-e-obesidade'
SEMAC = ('https://aquinoticias.com/viva-vida/saude-e-bem-estar/'
         'semaglutida-brasileira-veja-preco-e-indicacao-da-nova-caneta/')

# evid: bula (PDF do fabricante lido) | imprensa (reportagem que cita a
# Anvisa; confirmar no Bulário) | nenhuma (sem fonte da indicação).
# ind: P = controle de peso, D = diabetes tipo 2.
# pk: (meia-vida h, tmax mín h, tmax máx h, biodisp %, trecho da bula)
PRODUTOS = {
    '117660039': dict(ind='P', evid='bula', src=NN + 'Wegovy_Bula_Profissional.pdf',
        rotulo='Bula profissional Wegovy (EU-PI 20251212 + FDA 19/Mar/2026), seção 1. Indicações',
        pk=(168, None, None, 89, 'meia-vida de eliminação de aproximadamente 1 semana (Propriedades Farmacocinéticas); a bula não informa Tmax'),
        folheto=NN + 'Wegovy_Bula_Profissional.pdf'),
    '117660042': dict(ind='P', evid='bula', src=NN + 'Poviztra_Bula_Profissional.pdf',
        rotulo='Bula profissional Poviztra (Bula Wegovy 04/05/2026, v. 01), seção 1. Indicações',
        pk=(168, None, None, 89, 'meia-vida de eliminação de aproximadamente 1 semana (Propriedades Farmacocinéticas); a bula não informa Tmax'),
        folheto=NN + 'Poviztra_Bula_Profissional.pdf'),
    '117660032': dict(ind='P', evid='bula', src=NN + 'Saxenda_Bula_Profissional1.pdf',
        rotulo='Bula profissional Saxenda (CCDS v 10.0 + EU-PI 22/11/2024, v.3), seção 1. Indicações',
        pk=(13, 11, 11, 55, 'concentração máxima aproximadamente 11 horas após a administração; meia-vida de eliminação de aproximadamente 13 horas (Propriedades Farmacocinéticas)'),
        folheto=NN + 'Saxenda_Bula_Profissional1.pdf'),
    '112600202': dict(ind='PD', evid='bula', src=LILLY,
        rotulo='Bula profissional Mounjaro (aprovada pela Anvisa em 22/04/2026), seção 1. Indicações',
        pk=(120, 8, 72, 80, 'concentração máxima alcançada entre 8 e 72 horas; meia-vida de eliminação de aproximadamente 5 dias (Propriedades farmacocinéticas)'),
        folheto=LILLY),
    '117660036': dict(ind='D', evid='bula', src=NN + 'Ozempic_3mL_1mg_Bula_Profissional.pdf',
        rotulo='Bula profissional Ozempic 1 mg (EU-PI 20251203 + US-PI 03022025, v. 03), seção 1. Indicações',
        pk=(168, 24, 72, 89, 'concentração máxima obtida em 1 a 3 dias após a dose; meia-vida de aproximadamente 1 semana (Dados farmacocinéticos)'),
        folheto=NN + 'Ozempic_3mL_1mg_Bula_Profissional.pdf'),
    '117660043': dict(ind='D', evid='bula', src=NN + 'Bula_Profissional_Extensior_3_ml.pdf',
        rotulo='Bula profissional Extensior 1 mg (Bula Ozempic 17/04/2026, v. 01), seção 1. Indicações',
        pk=(168, 24, 72, 89, 'concentração máxima obtida em 1 a 3 dias após a dose; meia-vida de aproximadamente 1 semana (Dados farmacocinéticos)'),
        folheto=NN + 'Bula_Profissional_Extensior_3_ml.pdf'),
    '117660028': dict(ind='D', evid='bula', src=NN + 'Victoza_Bula_Profissional-05-01.pdf',
        rotulo='Bula profissional Victoza (EU-PI 22/11/2024, v.01), seção 1. Indicações',
        pk=(13, 8, 12, 55, 'concentração máxima 8-12 horas após a dose; meia-vida de eliminação de aproximadamente 13 horas (Absorção/Eliminação)'),
        folheto=NN + 'Victoza_Bula_Profissional-05-01.pdf'),
    # --- Indicação informada por reportagem que cita a Anvisa (a confirmar) ---
    '135170106': dict(ind='PD', evid='imprensa', src=MODU,
        rotulo='Agência Brasil, 30/11/2026: Moduclick indicado para perda e controle de peso em adultos e diabetes tipo 2'),
    '102351493': dict(ind='P', evid='imprensa', src=BAND,
        rotulo='Band, 07/12/2026: Ozivy (registro de 07/12/2026) para controle de peso, por comparabilidade com o Wegovy'),
    '102351448': dict(ind='P', evid='imprensa', src=GENL,
        rotulo='Agência Brasil, 08/09/2026: Olire indicado para obesidade (matriz dos genéricos de liraglutida da EMS)'),
    '174650028': dict(ind='P', evid='imprensa', src=JB,
        rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Lyrza para obesidade'),
    '174650027': dict(ind='P', evid='imprensa', src=JB,
        rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Wylovol para obesidade'),
    # --- Somente diabetes tipo 2, por reportagem ---
    '102351473': dict(ind='D', evid='imprensa', src=JB,
        rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Ozivy (registro de 26/05/2026) para diabetes tipo 2'),
    '139000010': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Owozy para diabetes tipo 2'),
    '146820128': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Seemasun para diabetes tipo 2'),
    '155840721': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Zempneo para diabetes tipo 2'),
    '178171007': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Semavy para diabetes tipo 2'),
    '123520303': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Orsema para diabetes tipo 2'),
    '105831066': dict(ind='D', evid='imprensa', src=SEMAC, rotulo='Aqui Notícias, 2026: Semaclique aprovado exclusivamente para diabetes tipo 2'),
    '151430112': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Embeltah para diabetes'),
    '105730209': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Sevema para diabetes'),
    '174650026': dict(ind='D', evid='imprensa', src=JB, rotulo='Jornal de Brasília/Folhapress, 29/10/2026: Aribet para diabetes'),
    '174650029': dict(ind='D', evid='imprensa', src=MODU, rotulo='Agência Brasil, 30/11/2026: Conlira indicado para diabetes tipo 2'),
    '100330240': dict(ind='D', evid='imprensa', src=BAND, rotulo='Band, 07/12/2026: Glinovy para diabetes tipo 2'),
    '102351447': dict(ind='D', evid='imprensa', src=GENL, rotulo='Agência Brasil, 08/09/2026: Lirux indicado para diabetes tipo 2'),
    # --- Sem fonte individual da indicação: não classificar ---
    '105831062': dict(ind='', evid='nenhuma', nota='Similar (Germed). Nenhuma fonte consultada informa a indicação.'),
    '102351480': dict(ind='', evid='nenhuma', nota='Similar (EMS, clone). Nenhuma fonte consultada informa a indicação.'),
    '139000015': dict(ind='', evid='nenhuma', nota='Similar (Ávita Care). Não encontrado em nenhuma fonte consultada.'),
    '102351478': dict(ind='', evid='nenhuma', nota='Genérico de semaglutida. Reportagens não dizem a indicação desta apresentação.'),
    '105831067': dict(ind='', evid='nenhuma', nota='Genérico de semaglutida. Reportagens não dizem a indicação desta apresentação.'),
    '139000014': dict(ind='', evid='nenhuma', nota='Genérico de semaglutida. Reportagens não dizem a indicação desta apresentação.'),
    '102351482': dict(ind='', evid='nenhuma', nota='Genérico de liraglutida EMS: reportagem cita Olire (peso) e Lirux (diabetes) como matrizes, sem dizer qual registro é qual.'),
    '102351483': dict(ind='', evid='nenhuma', nota='Genérico de liraglutida EMS: reportagem cita Olire (peso) e Lirux (diabetes) como matrizes, sem dizer qual registro é qual.'),
    '112600208': dict(ind='', evid='nenhuma', nota='Mounjaro Multidose: reportagens divergem (diabetes; diabetes e obesidade). Bula não lida.'),
}


def ler_cmed(caminho):
    z = zipfile.ZipFile(caminho)
    ss = [''.join(t.text or '' for t in si.iter(NS + 't'))
          for si in ET.fromstring(z.read('xl/sharedStrings.xml'))]
    folha = 'xl/worksheets/sheet2.xml'
    linhas = []
    for _, el in ET.iterparse(z.open(folha)):
        if el.tag == NS + 'row':
            r = []
            for c in el.findall(NS + 'c'):
                v = c.find(NS + 'v')
                r.append(''.join(t.text or '' for t in c.iter(NS + 't')) if v is None
                         else ss[int(v.text)] if c.get('t') == 's' else v.text)
            linhas.append(r)
            el.clear()
    cab = linhas[0]
    assert cab[0] == 'SUBSTÂNCIA' and cab[4] == 'REGISTRO', cab[:6]
    return linhas[1:]


def ler_dados(caminho):
    out = {}
    for r in csv.DictReader(open(caminho, encoding='latin1'), delimiter=';'):
        reg = r['NUMERO_REGISTRO_PRODUTO']
        if r['SITUACAO_REGISTRO'] == 'Ativo':
            out[reg] = r
    return out


def fmt_reg(r9):
    return f'{r9[0]}.{r9[1:5]}.{r9[5:]}'


def dq(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$') + "'"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--cmed', required=True)
    ap.add_argument('--dados', required=True)
    ap.add_argument('--consulta', required=True)
    ap.add_argument('--saida-dart', default='lib/pens/pen_catalog_data.dart')
    ap.add_argument('--saida-doc', default='docs/canetas-catalogo.md')
    a = ap.parse_args()

    dados = ler_dados(a.dados)
    produtos = {}
    for r in ler_cmed(a.cmed):
        if len(r) < 12 or not SUBST.search(r[0]):
            continue
        apres = r[9]
        if EXCLUI.search(apres) or not CANETA.search(apres):
            continue
        cod13 = r[4].strip()
        r9 = cod13[:9]
        produtos.setdefault(r9, dict(nome=r[8].strip(), subst=r[0].strip(),
                                     cat=r[11].strip(), apres=[]))
        m = re.match(r'^\s*([\d,]+ MG/ML)', apres)
        produtos[r9]['apres'].append((cod13, m.group(1) if m else '',
                                      re.sub(r'\s+', ' ', apres).strip()))

    faltam = sorted(set(produtos) - set(PRODUTOS))
    if faltam:
        sys.exit(f'Classifique os registros novos: {faltam}')
    # Registros ativos ainda sem preço na CMED: sem apresentações oficiais.
    # Nunca inventamos apresentação; a pessoa confere no Bulário.
    for r9 in sorted(set(PRODUTOS) - set(produtos)):
        dd = dados.get(r9)
        if not dd:
            sys.exit(f'Registro {r9} sem situação Ativo nos dados abertos')
        produtos[r9] = dict(nome=dd['NOME_PRODUTO'].strip(),
                            subst=dd['PRINCIPIO_ATIVO'].strip(),
                            cat=dd['CATEGORIA_REGULATORIA'], apres=[])

    ordem = {'bula': 0, 'imprensa': 1, 'nenhuma': 2}
    itens = sorted(produtos.items(),
                   key=lambda kv: (ordem[PRODUTOS[kv[0]]['evid']],
                                   'P' not in PRODUTOS[kv[0]]['ind'],
                                   kv[1]['nome'], kv[0]))
    d = [f"""// GERADO por scripts/gerar_catalogo_canetas.py em {a.consulta}. Não edite à mão.
// Registro, situação, validade e empresa: dados abertos da Anvisa. Apresentações:
// lista CMED. Indicação: bula lida ou reportagem que cita a Anvisa (ver `evidence`).
part of 'pen_catalog.dart';

const penCatalog = <PenProduct>["""]
    doc = [f"""# Catálogo de canetas: fontes por apresentação

Gerado em {a.consulta} por `scripts/gerar_catalogo_canetas.py`. Dados de registro:
[dados abertos da Anvisa]({DADOS_URL}) (somente registros **Ativos**); apresentações:
[lista CMED]({CMED_URL}) (PMC de 24/12/2026). A consulta individual ao
[Bulário Eletrônico](https://consultas.anvisa.gov.br/#/bulario/) **não foi possível**
a partir da automação (bloqueio a robôs): a pessoa deve conferir lá cada bula.

Evidência da indicação: **bula lida** = PDF do fabricante lido; **imprensa** =
reportagem que cita a Anvisa, a confirmar no Bulário; **sem fonte** = não classificar.
"""]
    for r9, p in itens:
        m = PRODUTOS[r9]
        dd = dados.get(r9)
        if not dd:
            sys.exit(f'Registro {r9} ({p["nome"]}) sem situação Ativo nos dados abertos')
        empresa = re.sub(r'^\d+\s*-\s*', '', dd['EMPRESA_DETENTORA_REGISTRO']).strip()
        pid = f'{re.sub(r"[^a-z0-9]+", "-", p["nome"].lower()).strip("-")}-{r9}'
        ind = ', '.join(sorted({'PenIndication.weightControl' if c == 'P'
                                else 'PenIndication.type2Diabetes' for c in m['ind']}))
        ev = {'bula': 'PenEvidence.leaflet', 'imprensa': 'PenEvidence.press',
              'nenhuma': 'PenEvidence.none'}[m['evid']]
        pk = 'null'
        if m.get('pk'):
            hl, lo, hi, f, trecho = m['pk']
            pk = ('PenPk(halfLifeHours: %s, tmaxMinHours: %s, tmaxMaxHours: %s, '
                  'bioavailabilityPercent: %s, quote: %s)') % (
                float(hl), 'null' if lo is None else float(lo),
                'null' if hi is None else float(hi), float(f), dq(trecho))
        d.append(f"""  PenProduct(
    id: {dq(pid)},
    commercialName: {dq(p['nome'].title() if p['nome'].isupper() else p['nome'])},
    activeIngredient: {dq(p['subst'].lower())},
    holder: {dq(empresa)},
    category: {dq(dd['CATEGORIA_REGULATORIA'] or p['cat'])},
    registrationNumber: {dq(fmt_reg(r9))},
    registrationFinalized: {dq(dd['DATA_FINALIZACAO_PROCESSO'])},
    registrationValidUntil: {dq(dd['DATA_VENCIMENTO_REGISTRO'][:2] + '/' + dd['DATA_VENCIMENTO_REGISTRO'][2:])},
    indications: <PenIndication>{{{ind}}},
    evidence: {ev},
    indicationSourceUrl: {dq(m.get('src', ''))},
    indicationSourceLabel: {dq(m.get('rotulo', ''))},
    leafletUrl: {dq(m['folheto']) if m.get('folheto') else 'null'},
    note: {dq(m['nota']) if m.get('nota') else 'null'},
    pk: {pk},
    presentations: [""")
        doc.append(f"\n## {p['nome']} — registro {fmt_reg(r9)}\n")
        doc.append(f"- Princípio ativo: {p['subst'].lower()}; empresa: {empresa}; "
                   f"categoria: {dd['CATEGORIA_REGULATORIA']}; finalização do processo: "
                   f"{dd['DATA_FINALIZACAO_PROCESSO']}; validade: "
                   f"{dd['DATA_VENCIMENTO_REGISTRO'][:2]}/{dd['DATA_VENCIMENTO_REGISTRO'][2:]}.")
        ind_txt = {'P': 'controle de peso', 'D': 'diabetes tipo 2'}
        doc.append('- Indicação: ' + (' e '.join(ind_txt[c] for c in m['ind']) or 'não identificada')
                   + f" — evidência: **{ {'bula':'bula lida','imprensa':'imprensa (confirmar no Bulário)','nenhuma':'sem fonte'}[m['evid']] }**.")
        doc.append('- Fonte da indicação: ' + (f"[{m['rotulo']}]({m['src']})" if m.get('src') else m.get('nota', '')))
        if m.get('pk'):
            doc.append(f"- Farmacocinética (bula): {m['pk'][4]}.")
        doc.append('\n| Código da apresentação (CMED) | Concentração | Apresentação (texto CMED) | Fonte |\n|---|---|---|---|')
        for cod13, conc, texto in sorted(set(p['apres'])):
            d.append(f"      PenPresentation(id: {dq('p' + cod13)}, registrationCode: {dq(cod13)}, "
                     f"concentration: {dq(conc.replace(' MG/ML', ' mg/mL'))}, "
                     f"cmedDescription: {dq(texto)}),")
            doc.append(f"| {cod13} | {conc.replace(' MG/ML', ' mg/mL')} | {texto} | CMED PMC 24/12/2026 |")
        if not p['apres']:
            doc.append('| — | — | Ainda sem apresentação na lista CMED de 24/12/2026; conferir no Bulário | — |')
        d.append('    ],\n  ),')
    d.append('];\n')
    open(a.saida_dart, 'w', encoding='utf-8').write('\n'.join(d))
    open(a.saida_doc, 'w', encoding='utf-8').write('\n'.join(doc) + '\n')
    print(len(itens), 'registros;', sum(len(p['apres']) for _, p in itens), 'apresentações')


if __name__ == '__main__':
    main()
