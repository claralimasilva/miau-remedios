# Batch 7 — Conferência visual

## Reproduzir as folhas de combinações

Em checkout limpo, com Flutter configurado:

```sh
flutter pub get
flutter test --run-skipped --tags sheet test/mascot_sheet_test.dart
```

Abra `docs/loja/combinacoes-claro.png` e `docs/loja/combinacoes-escuro.png`.
O catálogo tem 11 aparências e quatro opções (incluindo sem acessório).
Confira os 44 casos por tema, inclusive a indicação de indisponibilidade do
laço de Agenda em dia. A coroa permanece ao lado da orelha para evitar cobrir
a touca; verificar visualmente antes de mover ou redimensionar.

## Capturas do README

Em um emulador ou perfil Android de teste, instale o APK e use exclusivamente
medicamentos, nome, doses e horários inventados. Não importe backup pessoal
nem conecte conta real. Use o mesmo aparelho, densidade e dados de exemplo
nos dois temas.

Capture Início, cadastro e relatórios, nos modos claro e escuro. Com a tela
correspondente aberta, use, por exemplo:

```sh
adb exec-out screencap -p > docs/capturas/doses.png
```

Repita para cadastro.png, relatorios.png e os três nomes com sufixo -escuro.
Revise as imagens antes de versionar; não publique dados pessoais, notificações
do sistema ou nomes reais.

## Aceitação manual

- [ ] Conferir as duas folhas de combinações, coroa e laço.
- [ ] Conferir gato no início, Sobre, diálogos e widget Android pequeno/grande.
- [ ] Conferir loja, saldo, prévia, fonte ampliada e contraste em ambos os temas.
- [ ] Testar troca de Agenda em dia para outra aparência com laço comprado;
      remover o acessório oculto também deve funcionar.
- [ ] Substituir as seis capturas antigas e conferir README.
- [ ] Instalar APK de atualização preservando dados locais.

Os testes de catálogo e layout não substituem inspeção visual nem teste em
dispositivo. A aprovação de segurança do backup é separada (#5).
