# Changelog

## [Não lançado]

- Base da Conta Miau opcional, sem envio de dados de saúde.
- Redução da exposição de dados em logs e notificações na tela bloqueada.
- Persistência de perfil e tema durante a restauração local.

## [1.0.35] - 2026-12-10

### Documentação

- Atualiza changelog v1.0.34 [skip ci]
- Adiciona capturas do Miau Remédios ao README
- Inclui capturas em modo escuro no README

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.34...3c3a0e57281a23612bbae4f477efe73e8b1dc559)

## [1.0.34] - 2026-12-08

### Documentação

- Atualiza changelog v1.0.33 [skip ci]

### Outras melhorias

- Redesign PDF report with Miau pink cards and health summary
- Fix PDF report Dart string interpolation

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.33...40f16bdb5748252d191ab6102d64ee4a852cba98)

## [1.0.33] - 2026-12-08

### Documentação

- Atualiza changelog v1.0.32 [skip ci]

### Outras melhorias

- Clean stale reminders and deduplicate dose history
- Preserve dose history while normalizing saves
- Consolidate duplicate widget dose records
- Test duplicate dose history normalization
- Fix dose normalization test ordering expectation
- Clear obsolete follow-up notifications already displayed
- Avoid false historical misses after schedule changes
- Test historical schedule mismatch reporting

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.32...288ce5acbffd20be8758297a41bcd4af57903d87)

## [1.0.32] - 2026-12-07

### Documentação

- Atualiza changelog v1.0.31 [skip ci]

### Outras melhorias

- Add average dose-time suggestions to reports
- Test average dose-time suggestions and edge cases
- Fix syntax in dose-time suggestion test
- Use integer minute difference in dose-time suggestions
- Fix malformed DoseRecord test syntax

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.31...f51d60970c37c468ff91550c2fd1db842dc69f56)

## [1.0.31] - 2026-12-06

### Documentação

- Atualiza changelog v1.0.30 [skip ci]

### Outras melhorias

- Make dialogs use a quick bubbly pop transition
- Add unit tests for medication models and dose calculations
- Fix dialog transition compatibility with Flutter SDK

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.30...d35b48971c281dde2fef7b7bdab328d9e7a73fd6)

## [1.0.30] - 2026-12-06

### Novidades

- Melhorar changelog e diálogos animados

### Correções

- Separar contador no cabeçalho do widget
- Corrigir leitura do changelog e animação do popup
- Preservar metadados do build ao atualizar changelog
- Ocultar link técnico no popup de changelog
- Tornar leitura de seções do changelog mais robusta
- Reparar parser de seções do changelog
- Restaurar e estabilizar leitura do changelog
- Corrigir escapes do parser e animação do popup
- Corrigir parser Dart do changelog
- Estabilizar parser do changelog
- Restaurar arquivo principal e corrigir parser do changelog

### Documentação

- Adicionar changelog versionado

### Outras melhorias

- Gerar changelog versionado automaticamente
- Adicionar gerador de changelog por versão

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.29...9095010ae8e0effb5fe876a0bb2452c20ac70bce)

As alterações de cada versão são geradas automaticamente a partir dos commits incluídos na publicação.
