# Batch 2 — validação do despertador

## Comportamento

- A Activity verifica a ação SELECT_NOTIFICATION, o modo, o tipo e a faixa de ID do payload e a notificação alta ativa do próprio aplicativo. Somente então habilita as flags de tela bloqueada; o fluxo Flutter ainda valida a ocorrência, o histórico e o modo atual.
- Enquanto o aparelho está bloqueado, uma tela nativa genérica cobre o Flutter, inclusive inicialização e diálogos. Não contém nome de remédio, quantidade, histórico ou outros dados pessoais. A acessibilidade do conteúdo subjacente e capturas são bloqueadas durante essa tela.
- Desligar não registra a dose e não cancela a agenda futura. Adiar usa a mesma identidade da ocorrência, inclusive UTC quando disponível. Uma dose indisponível não admite novo adiamento.
- O som contínuo da Activity para ao sair dela; não reinicia automaticamente. Sem autorização de tela cheia ou em caso de falha na abertura, a notificação Android permanece como fallback. O Android e o fabricante decidem quando o full-screen intent pode efetivamente abrir a tela.
- As filas de apresentação e de ações em primeiro plano são independentes. Ações de notificação e adiamentos da tela são serializados no isolate principal. A ação de adiamento em background é tratada separadamente e revalida os dados persistidos; os testes em dispositivo devem cobrir corridas entre isolates.
- Os modos Miau, alarme, ambos e silencioso usam canais distintos. O silencioso v2 é reaproveitado do Batch 1. O sistema permite que o usuário altere os canais.
- Os WAVs originais e keep.xml estão versionados. Gradle gera o combinado. O CI constrói o APK em checkout limpo, sem configurar_android.sh, e inspeciona os três WAVs e as regras de retenção.

## Roteiro físico (ainda não validado)

Use medicamentos fictícios. Verifique Android 14+ e outra versão disponível:

1. Testar os quatro modos nas configurações, com tela bloqueada e desbloqueada. Conferir som, vibração, tela cheia e nenhum registro criado pelo teste.
2. Agendar lembrete real em cada modo. Com o app aberto em uma tela que contém dados fictícios, bloquear a tela e aguardar o alarme. Nenhum dado de saúde pode aparecer, mesmo por um instante. Conferir TalkBack.
3. Repetir após encerrar o processo, ao retornar da Home e após reiniciar o aparelho. Negar a permissão de tela cheia e confirmar fallback. Negar alarmes exatos e confirmar erro.
4. Desligar sem registrar, confirmar dose ainda pendente e futuro alarme intacto. Adiar 5, 10 e 15 min, inclusive várias vezes. Registrar ou excluir uma dose antes de tentar adiá-la e conferir mensagem sem opção de repetir.
5. Agendar dois alarmes simultâneos. Enquanto o primeiro estiver na tela, processar Tomei/Pulei da outra dose pela notificação; confirmar histórico sem duplicatas. Testar também adiar na notificação enquanto outra ação está sendo processada.
6. Pressionar Home e bloquear novamente: não pode ficar som contínuo órfão. Retornar e conferir estado e próximos lembretes.
7. Conferir que app aberto por launcher, widget ou notificação silenciosa nunca recebe flags de tela bloqueada.

Os testes unitários e o APK de CI não substituem esses testes físicos. Não considerar o modo silencioso garantido se o usuário tiver alterado o canal nas configurações do sistema.
