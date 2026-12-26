// GERADO por scripts/gerar_catalogo_canetas.py em 2026-12-25. Não edite à mão.
// Registro, situação, validade e empresa: dados abertos da Anvisa. Apresentações:
// lista CMED. Indicação: bula lida ou reportagem que cita a Anvisa (ver `evidence`).
part of 'pen_catalog.dart';

const penCatalog = <PenProduct>[
  PenProduct(
    id: 'mounjaro-112600202',
    commercialName: 'Mounjaro',
    activeIngredient: 'tirzepatida',
    holder: 'ELI LILLY DO BRASIL LTDA',
    category: 'Novo',
    registrationNumber: '1.1260.0202',
    registrationFinalized: '25/09/2023',
    registrationValidUntil: '09/2033',
    indications: <PenIndication>{
      PenIndication.type2Diabetes,
      PenIndication.weightControl
    },
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://delivery-p137454-e1438138.adobeaemcloud.com/adobe/assets/urn:aaid:aem:cff02b1c-6f55-4be3-aeca-bf901c5b6be2/renditions/original/as/MOUNJARO_IRMA_LIT_HCP_22APR26.pdf',
    indicationSourceLabel:
        'Bula profissional Mounjaro (aprovada pela Anvisa em 22/04/2026), seção 1. Indicações',
    leafletUrl:
        'https://delivery-p137454-e1438138.adobeaemcloud.com/adobe/assets/urn:aaid:aem:cff02b1c-6f55-4be3-aeca-bf901c5b6be2/renditions/original/as/MOUNJARO_IRMA_LIT_HCP_22APR26.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 120.0,
        tmaxMinHours: 8.0,
        tmaxMaxHours: 72.0,
        bioavailabilityPercent: 80.0,
        quote:
            'concentração máxima alcançada entre 8 e 72 horas; meia-vida de eliminação de aproximadamente 5 dias (Propriedades farmacocinéticas)'),
    presentations: [
      PenPresentation(
          id: 'p1126002020012',
          registrationCode: '1126002020012',
          concentration: '5 mg/mL',
          cmedDescription:
              '5 MG/ML SOL INJ SC CT 2 SER PREENC VD TRANS X 0,5 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020020',
          registrationCode: '1126002020020',
          concentration: '5 mg/mL',
          cmedDescription:
              '5 MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020039',
          registrationCode: '1126002020039',
          concentration: '10 mg/mL',
          cmedDescription:
              '10 MG/ML SOL INJ SC CT 2 SER PREENC VD TRANS X 0,5 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020047',
          registrationCode: '1126002020047',
          concentration: '10 mg/mL',
          cmedDescription:
              '10 MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020055',
          registrationCode: '1126002020055',
          concentration: '15 mg/mL',
          cmedDescription:
              '15 MG/ML SOL INJ SC CT 2 SER PREENC VD TRANS X 0,5 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020063',
          registrationCode: '1126002020063',
          concentration: '15 mg/mL',
          cmedDescription:
              '15 MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020071',
          registrationCode: '1126002020071',
          concentration: '20 mg/mL',
          cmedDescription:
              '20 MG/ML SOL INJ SC CT 2 SER PREENC VD TRANS X 0,5 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020081',
          registrationCode: '1126002020081',
          concentration: '20 mg/mL',
          cmedDescription:
              '20 MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020098',
          registrationCode: '1126002020098',
          concentration: '25 mg/mL',
          cmedDescription:
              '25 MG/ML SOL INJ SC CT 2 SER PREENC VD TRANS X 0,5 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020101',
          registrationCode: '1126002020101',
          concentration: '25 mg/mL',
          cmedDescription:
              '25 MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020111',
          registrationCode: '1126002020111',
          concentration: '30 mg/mL',
          cmedDescription:
              '30 MG/ML SOL INJ SC CT 2 SER PREENC VD TRANS X 0,5 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1126002020128',
          registrationCode: '1126002020128',
          concentration: '30 mg/mL',
          cmedDescription:
              '30 MG/ML SOL INJ SC CT 4 SER PREENC VD TRANS X 0,5 ML + 4 CAN APLIC'),
    ],
  ),
  PenProduct(
    id: 'poviztra-117660042',
    commercialName: 'Poviztra',
    activeIngredient: 'semaglutida',
    holder: 'NOVO NORDISK FARMACÊUTICA DO BRASIL LTDA',
    category: 'Biológico',
    registrationNumber: '1.1766.0042',
    registrationFinalized: '12/08/2024',
    registrationValidUntil: '08/2034',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Poviztra_Bula_Profissional.pdf',
    indicationSourceLabel:
        'Bula profissional Poviztra (Bula Wegovy 04/05/2026, v. 01), seção 1. Indicações',
    leafletUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Poviztra_Bula_Profissional.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 168.0,
        tmaxMinHours: null,
        tmaxMaxHours: null,
        bioavailabilityPercent: 89.0,
        quote:
            'meia-vida de eliminação de aproximadamente 1 semana (Propriedades Farmacocinéticas); a bula não informa Tmax'),
    presentations: [
      PenPresentation(
          id: 'p1176600420010',
          registrationCode: '1176600420010',
          concentration: '0,68 mg/mL',
          cmedDescription:
              '0,68 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600420029',
          registrationCode: '1176600420029',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600420037',
          registrationCode: '1176600420037',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600420045',
          registrationCode: '1176600420045',
          concentration: '2,27 mg/mL',
          cmedDescription:
              '2,27 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600420053',
          registrationCode: '1176600420053',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
    ],
  ),
  PenProduct(
    id: 'saxenda-117660032',
    commercialName: 'Saxenda',
    activeIngredient: 'liraglutida',
    holder: 'NOVO NORDISK FARMACÊUTICA DO BRASIL LTDA',
    category: 'Biológico',
    registrationNumber: '1.1766.0032',
    registrationFinalized: '29/02/2016',
    registrationValidUntil: '02/2036',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Saxenda_Bula_Profissional1.pdf',
    indicationSourceLabel:
        'Bula profissional Saxenda (CCDS v 10.0 + EU-PI 22/11/2024, v.3), seção 1. Indicações',
    leafletUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Saxenda_Bula_Profissional1.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 13.0,
        tmaxMinHours: 11.0,
        tmaxMaxHours: 11.0,
        bioavailabilityPercent: 55.0,
        quote:
            'concentração máxima aproximadamente 11 horas após a administração; meia-vida de eliminação de aproximadamente 13 horas (Propriedades Farmacocinéticas)'),
    presentations: [
      PenPresentation(
          id: 'p1176600320016',
          registrationCode: '1176600320016',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ CT X 1 CAR VD TRANS X 3 ML X 1 SIST APLIC PLAS'),
      PenPresentation(
          id: 'p1176600320024',
          registrationCode: '1176600320024',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ CT X 3 CAR VD TRANS X 3 ML X 3 SIST APLIC PLAS'),
      PenPresentation(
          id: 'p1176600320032',
          registrationCode: '1176600320032',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ CT X 5 CAR VD TRANS X 3 ML X 5 SIST APLIC PLAS'),
    ],
  ),
  PenProduct(
    id: 'wegovy-117660039',
    commercialName: 'Wegovy',
    activeIngredient: 'semaglutida',
    holder: 'NOVO NORDISK FARMACÊUTICA DO BRASIL LTDA',
    category: 'Biológico',
    registrationNumber: '1.1766.0039',
    registrationFinalized: '02/01/2023',
    registrationValidUntil: '01/2033',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Wegovy_Bula_Profissional.pdf',
    indicationSourceLabel:
        'Bula profissional Wegovy (EU-PI 20251212 + FDA 19/Mar/2026), seção 1. Indicações',
    leafletUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Wegovy_Bula_Profissional.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 168.0,
        tmaxMinHours: null,
        tmaxMaxHours: null,
        bioavailabilityPercent: 89.0,
        quote:
            'meia-vida de eliminação de aproximadamente 1 semana (Propriedades Farmacocinéticas); a bula não informa Tmax'),
    presentations: [
      PenPresentation(
          id: 'p1176600390022',
          registrationCode: '1176600390022',
          concentration: '0,68 mg/mL',
          cmedDescription:
              '0,68 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600390049',
          registrationCode: '1176600390049',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600390065',
          registrationCode: '1176600390065',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600390081',
          registrationCode: '1176600390081',
          concentration: '2,27 mg/mL',
          cmedDescription:
              '2,27 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
      PenPresentation(
          id: 'p1176600390103',
          registrationCode: '1176600390103',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS + 4 AGULHAS NOVOFINE PLUS'),
    ],
  ),
  PenProduct(
    id: 'extensior-117660043',
    commercialName: 'Extensior',
    activeIngredient: 'semaglutida',
    holder: 'NOVO NORDISK FARMACÊUTICA DO BRASIL LTDA',
    category: 'Biológico',
    registrationNumber: '1.1766.0043',
    registrationFinalized: '14/10/2024',
    registrationValidUntil: '10/2034',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Bula_Profissional_Extensior_3_ml.pdf',
    indicationSourceLabel:
        'Bula profissional Extensior 1 mg (Bula Ozempic 17/04/2026, v. 01), seção 1. Indicações',
    leafletUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Bula_Profissional_Extensior_3_ml.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 168.0,
        tmaxMinHours: 24.0,
        tmaxMaxHours: 72.0,
        bioavailabilityPercent: 89.0,
        quote:
            'concentração máxima obtida em 1 a 3 dias após a dose; meia-vida de aproximadamente 1 semana (Dados farmacocinéticos)'),
    presentations: [
      PenPresentation(
          id: 'p1176600430016',
          registrationCode: '1176600430016',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS (DOSES 0,25MG E 0,5 MG) + 6 AGULHAS NOVOFINE'),
      PenPresentation(
          id: 'p1176600430024',
          registrationCode: '1176600430024',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS (DOSES 1 MG) + 4 AGULHAS NOVOFINE'),
      PenPresentation(
          id: 'p1176600430032',
          registrationCode: '1176600430032',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS (DOSES 0,25MG E 0,5 MG)'),
      PenPresentation(
          id: 'p1176600430040',
          registrationCode: '1176600430040',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS (DOSES 1 MG)'),
    ],
  ),
  PenProduct(
    id: 'ozempic-117660036',
    commercialName: 'Ozempic',
    activeIngredient: 'semaglutida',
    holder: 'NOVO NORDISK FARMACÊUTICA DO BRASIL LTDA',
    category: 'Biológico',
    registrationNumber: '1.1766.0036',
    registrationFinalized: '06/08/2018',
    registrationValidUntil: '08/2028',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Ozempic_3mL_1mg_Bula_Profissional.pdf',
    indicationSourceLabel:
        'Bula profissional Ozempic 1 mg (EU-PI 20251203 + US-PI 03022025, v. 03), seção 1. Indicações',
    leafletUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Ozempic_3mL_1mg_Bula_Profissional.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 168.0,
        tmaxMinHours: 24.0,
        tmaxMaxHours: 72.0,
        bioavailabilityPercent: 89.0,
        quote:
            'concentração máxima obtida em 1 a 3 dias após a dose; meia-vida de aproximadamente 1 semana (Dados farmacocinéticos)'),
    presentations: [
      PenPresentation(
          id: 'p1176600360042',
          registrationCode: '1176600360042',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS (DOSES 0,25MG E 0,5 MG) + 6 AGULHAS NOVOFINE'),
      PenPresentation(
          id: 'p1176600360050',
          registrationCode: '1176600360050',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS (DOSES 1 MG) + 4 AGULHAS NOVOFINE'),
      PenPresentation(
          id: 'p1176600360069',
          registrationCode: '1176600360069',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 1,5 ML + 1 SIST APLIC PLAS (DOSES 0,25MG E 0,5 MG)'),
      PenPresentation(
          id: 'p1176600360077',
          registrationCode: '1176600360077',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ CT X 1 CAR VD TRANS X 3 ML + 1 SIST APLIC PLAS (DOSES 1 MG)'),
    ],
  ),
  PenProduct(
    id: 'victoza-117660028',
    commercialName: 'Victoza',
    activeIngredient: 'liraglutida',
    holder: 'NOVO NORDISK FARMACÊUTICA DO BRASIL LTDA',
    category: 'Biológico',
    registrationNumber: '1.1766.0028',
    registrationFinalized: '29/03/2010',
    registrationValidUntil: '04/2030',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.leaflet,
    indicationSourceUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Victoza_Bula_Profissional-05-01.pdf',
    indicationSourceLabel:
        'Bula profissional Victoza (EU-PI 22/11/2024, v.01), seção 1. Indicações',
    leafletUrl:
        'https://www.novonordisk.com.br/content/dam/nncorp/br/pt/pdfs/bulas/hcp/Victoza_Bula_Profissional-05-01.pdf',
    note: null,
    pk: PenPk(
        halfLifeHours: 13.0,
        tmaxMinHours: 8.0,
        tmaxMaxHours: 12.0,
        bioavailabilityPercent: 55.0,
        quote:
            'concentração máxima 8-12 horas após a dose; meia-vida de eliminação de aproximadamente 13 horas (Absorção/Eliminação)'),
    presentations: [
      PenPresentation(
          id: 'p1176600280022',
          registrationCode: '1176600280022',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ CT 2 CARP VD TRANS X 3 ML + 2 SIST APLIC PLAS'),
    ],
  ),
  PenProduct(
    id: 'lyrza-174650028',
    commercialName: 'Lyrza',
    activeIngredient: 'liraglutida',
    holder: 'FARMA VISION IMPORTAÇÃO E EXPORTAÇÃO DE MEDICAMENTOS LTDA',
    category: 'Novo',
    registrationNumber: '1.7465.0028',
    registrationFinalized: '29/10/2026',
    registrationValidUntil: '10/2036',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Lyrza para obesidade',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'moduclick-135170106',
    commercialName: 'Moduclick',
    activeIngredient: 'semaglutida',
    holder: 'ALTHAIA S.A. INDUSTRIA FARMACEUTICA',
    category: 'Novo',
    registrationNumber: '1.3517.0106',
    registrationFinalized: '30/11/2026',
    registrationValidUntil: '11/2036',
    indications: <PenIndication>{
      PenIndication.type2Diabetes,
      PenIndication.weightControl
    },
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://agenciabrasil.ebc.com.br/saude/noticia/2026-11/anvisa-aprova-primeira-caneta-de-semaglutida-sintetica-para-emagrecer',
    indicationSourceLabel:
        'Agência Brasil, 30/11/2026: Moduclick indicado para perda e controle de peso em adultos e diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1351701060017',
          registrationCode: '1351701060017',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC DESCARTÁVEL + 4 AGU'),
      PenPresentation(
          id: 'p1351701060025',
          registrationCode: '1351701060025',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC DESCARTÁVEL + 6 AGU'),
      PenPresentation(
          id: 'p1351701060033',
          registrationCode: '1351701060033',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 2 CAR VD TRANS X 1,5 ML + 2 CAN APLIC DESCARTÁVEL + 8 AGU'),
      PenPresentation(
          id: 'p1351701060041',
          registrationCode: '1351701060041',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 3 CAR VD TRANS X 1,5 ML + 3 CAN APLIC DESCARTÁVEL + 12 AGU'),
      PenPresentation(
          id: 'p1351701060051',
          registrationCode: '1351701060051',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 4 CAR VD TRANS X 1,5 ML + 4 CAN APLIC DESCARTÁVEL + 16 AGU'),
      PenPresentation(
          id: 'p1351701060068',
          registrationCode: '1351701060068',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 5 CAR VD TRANS X 1,5 ML + 5 CAN APLIC DESCARTAVÁVEL + 20 AGU'),
      PenPresentation(
          id: 'p1351701060076',
          registrationCode: '1351701060076',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 6 CAR VD TRANS X 1,5 ML + 6 CAN APLIC DESCARTÁVEL + 24 AGU'),
      PenPresentation(
          id: 'p1351701060084',
          registrationCode: '1351701060084',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC DESCARTÁVEL + 4 AGU'),
      PenPresentation(
          id: 'p1351701060092',
          registrationCode: '1351701060092',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 2 CAR VD TRANS X 3 ML + 2 CAN APLIC DESCARTÁVEL + 8 AGU'),
      PenPresentation(
          id: 'p1351701060106',
          registrationCode: '1351701060106',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT X 3 CAR VD TRANS X 3 ML + 3 CAN APLIC DESCARTÁVEL + 12 AGU'),
      PenPresentation(
          id: 'p1351701060114',
          registrationCode: '1351701060114',
          concentration: '2,27 mg/mL',
          cmedDescription:
              '2,27 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC DESCARTÁVEL + 4 AGU'),
      PenPresentation(
          id: 'p1351701060122',
          registrationCode: '1351701060122',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC DESCARTÁVEL + 4 AGU'),
      PenPresentation(
          id: 'p1351701060130',
          registrationCode: '1351701060130',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT X 2 CAR VD TRANS X 3 ML + 2 CAN APLIC DESCARTÁVEL + 8 AGU'),
      PenPresentation(
          id: 'p1351701060149',
          registrationCode: '1351701060149',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT X 3 CAR VD TRANS X 3 ML + 3 CAN APLIC DESCARTÁVEL + 12 AGU'),
    ],
  ),
  PenProduct(
    id: 'olire-102351448',
    commercialName: 'Olire',
    activeIngredient: 'liraglutida',
    holder: 'EMS S/A',
    category: 'Novo',
    registrationNumber: '1.0235.1448',
    registrationFinalized: '24/12/2024',
    registrationValidUntil: '12/2034',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://agenciabrasil.ebc.com.br/saude/noticia/2026-09/anvisa-aprova-genericos-de-medicamentos-contra-diabetes-e-obesidade',
    indicationSourceLabel:
        'Agência Brasil, 08/09/2026: Olire indicado para obesidade (matriz dos genéricos de liraglutida da EMS)',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1023514480011',
          registrationCode: '1023514480011',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1023514480021',
          registrationCode: '1023514480021',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 3 CAR VD TRANS X 3 ML + 3 CAN APLIC'),
      PenPresentation(
          id: 'p1023514480038',
          registrationCode: '1023514480038',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 5 CAR VD TRANS X 3 ML + 5 CAN APLIC'),
    ],
  ),
  PenProduct(
    id: 'ozivy-102351493',
    commercialName: 'Ozivy',
    activeIngredient: 'semaglutida',
    holder: 'EMS S/A',
    category: 'Novo',
    registrationNumber: '1.0235.1493',
    registrationFinalized: '07/12/2026',
    registrationValidUntil: '12/2036',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://www.band.com.br/saude/anvisa-aprova-primeira-caneta-para-controle-de-peso-fabricada-no-brasil',
    indicationSourceLabel:
        'Band, 07/12/2026: Ozivy (registro de 07/12/2026) para controle de peso, por comparabilidade com o Wegovy',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1023514930017',
          registrationCode: '1023514930017',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1023514930025',
          registrationCode: '1023514930025',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 1,5 ML + 2 CAN APLIC + 10 AGU'),
      PenPresentation(
          id: 'p1023514930033',
          registrationCode: '1023514930033',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
      PenPresentation(
          id: 'p1023514930041',
          registrationCode: '1023514930041',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 3 ML + 2 CAN APLIC + 8 AGU'),
      PenPresentation(
          id: 'p1023514930051',
          registrationCode: '1023514930051',
          concentration: '2,27 mg/mL',
          cmedDescription:
              '2,27 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
      PenPresentation(
          id: 'p1023514930068',
          registrationCode: '1023514930068',
          concentration: '2,27 mg/mL',
          cmedDescription:
              '2,27 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 3 ML + 2 CAN APLIC + 8 AGU'),
      PenPresentation(
          id: 'p1023514930076',
          registrationCode: '1023514930076',
          concentration: '2,27 mg/mL',
          cmedDescription:
              '2,27 MG/ML SOL INJ SC CT 3 CAR VD TRANS X 3 ML + 3 CAN APLIC + 12 AGU'),
      PenPresentation(
          id: 'p1023514930084',
          registrationCode: '1023514930084',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
      PenPresentation(
          id: 'p1023514930092',
          registrationCode: '1023514930092',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 3 ML + 2 CAN APLIC + 8 AGU'),
      PenPresentation(
          id: 'p1023514930106',
          registrationCode: '1023514930106',
          concentration: '3,2 mg/mL',
          cmedDescription:
              '3,2 MG/ML SOL INJ SC CT 3 CAR VD TRANS X 3 ML + 3 CAN APLIC + 12 AGU'),
    ],
  ),
  PenProduct(
    id: 'wylovol-174650027',
    commercialName: 'Wylovol',
    activeIngredient: 'liraglutida',
    holder: 'FARMA VISION IMPORTAÇÃO E EXPORTAÇÃO DE MEDICAMENTOS LTDA',
    category: 'Novo',
    registrationNumber: '1.7465.0027',
    registrationFinalized: '29/10/2026',
    registrationValidUntil: '10/2036',
    indications: <PenIndication>{PenIndication.weightControl},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Wylovol para obesidade',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'aribet-174650026',
    commercialName: 'Aribet',
    activeIngredient: 'liraglutida',
    holder: 'FARMA VISION IMPORTAÇÃO E EXPORTAÇÃO DE MEDICAMENTOS LTDA',
    category: 'Novo',
    registrationNumber: '1.7465.0026',
    registrationFinalized: '29/10/2026',
    registrationValidUntil: '10/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Aribet para diabetes',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'conlira-174650029',
    commercialName: 'Conlira',
    activeIngredient: 'liraglutida',
    holder: 'FARMA VISION IMPORTAÇÃO E EXPORTAÇÃO DE MEDICAMENTOS LTDA',
    category: 'Novo',
    registrationNumber: '1.7465.0029',
    registrationFinalized: '30/11/2026',
    registrationValidUntil: '11/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://agenciabrasil.ebc.com.br/saude/noticia/2026-11/anvisa-aprova-primeira-caneta-de-semaglutida-sintetica-para-emagrecer',
    indicationSourceLabel:
        'Agência Brasil, 30/11/2026: Conlira indicado para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'embeltah-151430112',
    commercialName: 'Embeltah',
    activeIngredient: 'semaglutida',
    holder: 'DR. REDDYS FARMACÊUTICA DO BRASIL LTDA',
    category: 'Novo',
    registrationNumber: '1.5143.0112',
    registrationFinalized: '29/10/2026',
    registrationValidUntil: '10/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Embeltah para diabetes',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1514301120010',
          registrationCode: '1514301120010',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1514301120029',
          registrationCode: '1514301120029',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGULHAS'),
    ],
  ),
  PenProduct(
    id: 'glinovy-100330240',
    commercialName: 'Glinovy',
    activeIngredient: 'semaglutida',
    holder: 'LIBBS FARMACÊUTICA LTDA',
    category: 'Novo',
    registrationNumber: '1.0033.0240',
    registrationFinalized: '07/12/2026',
    registrationValidUntil: '12/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://www.band.com.br/saude/anvisa-aprova-primeira-caneta-para-controle-de-peso-fabricada-no-brasil',
    indicationSourceLabel: 'Band, 07/12/2026: Glinovy para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1003302400011',
          registrationCode: '1003302400011',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1003302400028',
          registrationCode: '1003302400028',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1003302400036',
          registrationCode: '1003302400036',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1003302400044',
          registrationCode: '1003302400044',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'lirux-102351447',
    commercialName: 'Lirux',
    activeIngredient: 'liraglutida',
    holder: 'EMS S/A',
    category: 'Novo',
    registrationNumber: '1.0235.1447',
    registrationFinalized: '24/12/2024',
    registrationValidUntil: '12/2034',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://agenciabrasil.ebc.com.br/saude/noticia/2026-09/anvisa-aprova-genericos-de-medicamentos-contra-diabetes-e-obesidade',
    indicationSourceLabel:
        'Agência Brasil, 08/09/2026: Lirux indicado para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1023514470016',
          registrationCode: '1023514470016',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1023514470024',
          registrationCode: '1023514470024',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 3 ML + 2 CAN APLIC'),
      PenPresentation(
          id: 'p1023514470032',
          registrationCode: '1023514470032',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 3 CAR VD TRANS X 3 ML + 3 CAN APLIC'),
      PenPresentation(
          id: 'p1023514470040',
          registrationCode: '1023514470040',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 5 CAR VD TRANS X 3 ML + 5 CAN APLIC'),
      PenPresentation(
          id: 'p1023514470059',
          registrationCode: '1023514470059',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 10 CAR VD TRANS X 3 ML + 10 CAN APLIC'),
    ],
  ),
  PenProduct(
    id: 'orsema-123520303',
    commercialName: 'Orsema',
    activeIngredient: 'semaglutida',
    holder: 'RANBAXY FARMACÊUTICA LTDA',
    category: 'Similar',
    registrationNumber: '1.2352.0303',
    registrationFinalized: '29/07/2026',
    registrationValidUntil: '07/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Orsema para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1235203030010',
          registrationCode: '1235203030010',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1235203030029',
          registrationCode: '1235203030029',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'owozy-139000010',
    commercialName: 'Owozy',
    activeIngredient: 'semaglutida',
    holder: 'ÁVITA CARE IMPORTAÇÃO E DISTRIBUIÇÃO DE PRODUTOS LTDA.',
    category: 'Similar',
    registrationNumber: '1.3900.0010',
    registrationFinalized: '29/07/2026',
    registrationValidUntil: '07/2029',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Owozy para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1390000100013',
          registrationCode: '1390000100013',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1390000100021',
          registrationCode: '1390000100021',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'ozivy-102351473',
    commercialName: 'Ozivy',
    activeIngredient: 'semaglutida',
    holder: 'EMS S/A',
    category: 'Novo',
    registrationNumber: '1.0235.1473',
    registrationFinalized: '26/05/2026',
    registrationValidUntil: '05/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Ozivy (registro de 26/05/2026) para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1023514730018',
          registrationCode: '1023514730018',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1023514730026',
          registrationCode: '1023514730026',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 1,5 ML + 2 CAN APLIC + 10 AGU'),
      PenPresentation(
          id: 'p1023514730034',
          registrationCode: '1023514730034',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
      PenPresentation(
          id: 'p1023514730042',
          registrationCode: '1023514730042',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 3 ML + 2 CAN APLIC + 8 AGU'),
    ],
  ),
  PenProduct(
    id: 'seemasun-146820128',
    commercialName: 'Seemasun',
    activeIngredient: 'semaglutida',
    holder: 'SUN FARMACÊUTICA DO BRASIL LTDA',
    category: 'Novo',
    registrationNumber: '1.4682.0128',
    registrationFinalized: '29/07/2026',
    registrationValidUntil: '07/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Seemasun para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1468201280019',
          registrationCode: '1468201280019',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1468201280027',
          registrationCode: '1468201280027',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'semaclique-105831066',
    commercialName: 'Semaclique',
    activeIngredient: 'semaglutida',
    holder: 'GERMED FARMACEUTICA LTDA',
    category: 'Similar',
    registrationNumber: '1.0583.1066',
    registrationFinalized: '17/08/2026',
    registrationValidUntil: '08/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://aquinoticias.com/viva-vida/saude-e-bem-estar/semaglutida-brasileira-veja-preco-e-indicacao-da-nova-caneta/',
    indicationSourceLabel:
        'Aqui Notícias, 2026: Semaclique aprovado exclusivamente para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1058310660014',
          registrationCode: '1058310660014',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1058310660022',
          registrationCode: '1058310660022',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 1,5 ML + 2 CAN APLIC + 10 AGU'),
      PenPresentation(
          id: 'p1058310660030',
          registrationCode: '1058310660030',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
      PenPresentation(
          id: 'p1058310660049',
          registrationCode: '1058310660049',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT 2 CAR VD TRANS X 3 ML + 2 CAN APLIC + 8 AGU'),
    ],
  ),
  PenProduct(
    id: 'semavy-178171007',
    commercialName: 'Semavy',
    activeIngredient: 'semaglutida',
    holder: 'COSMED INDUSTRIA DE COSMETICOS E MEDICAMENTOS S.A.',
    category: 'Novo',
    registrationNumber: '1.7817.1007',
    registrationFinalized: '29/07/2026',
    registrationValidUntil: '07/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Semavy para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1781710070019',
          registrationCode: '1781710070019',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1781710070027',
          registrationCode: '1781710070027',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'sevema-105730209',
    commercialName: 'Sevema',
    activeIngredient: 'semaglutida',
    holder: 'ACHÉ LABORATÓRIOS FARMACÊUTICOS S.A',
    category: 'Novo',
    registrationNumber: '1.0573.0209',
    registrationFinalized: '29/10/2026',
    registrationValidUntil: '10/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Sevema para diabetes',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1057302090011',
          registrationCode: '1057302090011',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1057302090028',
          registrationCode: '1057302090028',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'zempneo-155840721',
    commercialName: 'Zempneo',
    activeIngredient: 'semaglutida',
    holder: 'BRAINFARMA INDÚSTRIA QUÍMICA E FARMACÊUTICA S.A',
    category: 'Novo',
    registrationNumber: '1.5584.0721',
    registrationFinalized: '29/07/2026',
    registrationValidUntil: '07/2036',
    indications: <PenIndication>{PenIndication.type2Diabetes},
    evidence: PenEvidence.press,
    indicationSourceUrl:
        'https://jornaldebrasilia.com.br/noticias/saude/anvisa-aprova-5-novas-canetas-para-diabetes-e-obesidade-total-chega-a-19-em-2026/',
    indicationSourceLabel:
        'Jornal de Brasília/Folhapress, 29/10/2026: Zempneo para diabetes tipo 2',
    leafletUrl: null,
    note: null,
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1558407210015',
          registrationCode: '1558407210015',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1558407210023',
          registrationCode: '1558407210023',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'liraclick-105831062',
    commercialName: 'Liraclick',
    activeIngredient: 'liraglutida',
    holder: 'GERMED FARMACEUTICA LTDA',
    category: 'Similar',
    registrationNumber: '1.0583.1062',
    registrationFinalized: '01/06/2026',
    registrationValidUntil: '06/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note: 'Similar (Germed). Nenhuma fonte consultada informa a indicação.',
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1058310620012',
          registrationCode: '1058310620012',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1058310620020',
          registrationCode: '1058310620020',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 3 CAR VD TRANS X 3 ML + 3 CAN APLIC'),
      PenPresentation(
          id: 'p1058310620039',
          registrationCode: '1058310620039',
          concentration: '6 mg/mL',
          cmedDescription:
              '6 MG/ML SOL INJ SC CT 5 CAR VD TRANS X 3 ML + 5 CAN APLIC'),
    ],
  ),
  PenProduct(
    id: 'liraglutida-102351482',
    commercialName: 'Liraglutida',
    activeIngredient: 'liraglutida',
    holder: 'EMS S/A',
    category: 'Genérico',
    registrationNumber: '1.0235.1482',
    registrationFinalized: '08/09/2026',
    registrationValidUntil: '09/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note:
        'Genérico de liraglutida EMS: reportagem cita Olire (peso) e Lirux (diabetes) como matrizes, sem dizer qual registro é qual.',
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'liraglutida-102351483',
    commercialName: 'Liraglutida',
    activeIngredient: 'liraglutida',
    holder: 'EMS S/A',
    category: 'Genérico',
    registrationNumber: '1.0235.1483',
    registrationFinalized: '08/09/2026',
    registrationValidUntil: '09/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note:
        'Genérico de liraglutida EMS: reportagem cita Olire (peso) e Lirux (diabetes) como matrizes, sem dizer qual registro é qual.',
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'loryvia-139000015',
    commercialName: 'Loryvia',
    activeIngredient: 'semaglutida',
    holder: 'ÁVITA CARE IMPORTAÇÃO E DISTRIBUIÇÃO DE PRODUTOS LTDA.',
    category: 'Similar',
    registrationNumber: '1.3900.0015',
    registrationFinalized: '10/11/2026',
    registrationValidUntil: '11/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note: 'Similar (Ávita Care). Não encontrado em nenhuma fonte consultada.',
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'mounjaro-multidose-112600208',
    commercialName: 'Mounjaro Multidose',
    activeIngredient: 'tirzepatida',
    holder: 'ELI LILLY DO BRASIL LTDA',
    category: 'Novo',
    registrationNumber: '1.1260.0208',
    registrationFinalized: '18/03/2026',
    registrationValidUntil: '03/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note:
        'Mounjaro Multidose: reportagens divergem (diabetes; diabetes e obesidade). Bula não lida.',
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1126002080015',
          registrationCode: '1126002080015',
          concentration: '4,17 mg/mL',
          cmedDescription:
              '4,17 MG/ML SOL INJ SC CT CAR VD TRANS X 2,4 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1126002080023',
          registrationCode: '1126002080023',
          concentration: '8,33 mg/mL',
          cmedDescription:
              '8,33 MG/ML SOL INJ SC CT CAR VD TRANS X 2,4 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1126002080031',
          registrationCode: '1126002080031',
          concentration: '12,5 mg/mL',
          cmedDescription:
              '12,5 MG/ML SOL INJ SC CT CAR VD TRANS X 2,4 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1126002080041',
          registrationCode: '1126002080041',
          concentration: '16,7 mg/mL',
          cmedDescription:
              '16,7 MG/ML SOL INJ SC CT CAR VD TRANS X 2,4 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1126002080058',
          registrationCode: '1126002080058',
          concentration: '20,8 mg/mL',
          cmedDescription:
              '20,8 MG/ML SOL INJ SC CT CAR VD TRANS X 2,4 ML + CAN APLIC'),
      PenPresentation(
          id: 'p1126002080066',
          registrationCode: '1126002080066',
          concentration: '25 mg/mL',
          cmedDescription:
              '25 MG/ML SOL INJ SC CT CAR VD TRANS X 2,4 ML + CAN APLIC'),
    ],
  ),
  PenProduct(
    id: 'semaglutida-102351478',
    commercialName: 'Semaglutida',
    activeIngredient: 'semaglutida',
    holder: 'EMS S/A',
    category: 'Genérico',
    registrationNumber: '1.0235.1478',
    registrationFinalized: '17/08/2026',
    registrationValidUntil: '08/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note:
        'Genérico de semaglutida. Reportagens não dizem a indicação desta apresentação.',
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'semaglutida-105831067',
    commercialName: 'Semaglutida',
    activeIngredient: 'semaglutida',
    holder: 'GERMED FARMACEUTICA LTDA',
    category: 'Genérico',
    registrationNumber: '1.0583.1067',
    registrationFinalized: '24/08/2026',
    registrationValidUntil: '08/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note:
        'Genérico de semaglutida. Reportagens não dizem a indicação desta apresentação.',
    pk: null,
    presentations: [],
  ),
  PenProduct(
    id: 'semaglutida-139000014',
    commercialName: 'Semaglutida',
    activeIngredient: 'semaglutida',
    holder: 'ÁVITA CARE IMPORTAÇÃO E DISTRIBUIÇÃO DE PRODUTOS LTDA.',
    category: 'Genérico',
    registrationNumber: '1.3900.0014',
    registrationFinalized: '10/11/2026',
    registrationValidUntil: '11/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note:
        'Genérico de semaglutida. Reportagens não dizem a indicação desta apresentação.',
    pk: null,
    presentations: [
      PenPresentation(
          id: 'p1390000140015',
          registrationCode: '1390000140015',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 1,5 ML + CAN APLIC + 6 AGU'),
      PenPresentation(
          id: 'p1390000140023',
          registrationCode: '1390000140023',
          concentration: '1,34 mg/mL',
          cmedDescription:
              '1,34 MG/ML SOL INJ SC CT CAR VD TRANS X 3 ML + CAN APLIC + 4 AGU'),
    ],
  ),
  PenProduct(
    id: 'ylum-c-102351480',
    commercialName: 'Yluméc',
    activeIngredient: 'semaglutida',
    holder: 'EMS S/A',
    category: 'Similar',
    registrationNumber: '1.0235.1480',
    registrationFinalized: '31/08/2026',
    registrationValidUntil: '08/2036',
    indications: <PenIndication>{},
    evidence: PenEvidence.none,
    indicationSourceUrl: '',
    indicationSourceLabel: '',
    leafletUrl: null,
    note: 'Similar (EMS, clone). Nenhuma fonte consultada informa a indicação.',
    pk: null,
    presentations: [],
  ),
];
