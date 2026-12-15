# Roteiro curto de teste em aparelho físico

Use dados fictícios. Instale o APK do PR **por cima da versão atual** (não desinstale antes) para validar a atualização.

## 1. Atualização e migração

1. Com a versão publicada instalada e pelo menos 2 medicamentos com horários, instale o APK novo por cima.
2. Abra o app: os medicamentos aparecem como "Todos os dias", com os mesmos horários, histórico, moedas, gato e acessório.
3. Em Configurações > Aplicativos > Miau Remédios > Notificações, confira que **não** há canal duplicado de alarmes.

## 2. Alarme com o app fechado (som e vibração)

1. Crie um medicamento diário para daqui a 3 minutos. Feche o app (remova dos recentes) e bloqueie a tela.
2. No horário, confira:
   - toca o som Miau e vibra;
   - **na tela bloqueada não aparece o nome do medicamento** (com "ocultar conteúdo sensível" ativado no Android);
   - desbloqueado, o nome aparece.
3. Toque em **Adiar**: o lembrete volta em 15 minutos, também sem o nome na tela bloqueada.
4. Toque em **Tomei**: as moedas sobem 5, e os lembretes de +1h e +6h daquela dose não aparecem.

## 3. Frequências

1. Crie um medicamento "A cada N dias" com N = 2 começando amanhã, com um horário daqui a poucos minutos. Confira que **hoje** ele não toca e não aparece em "Doses de hoje".
2. Crie uma cartela 21 + 7 com início há 22 dias: a lista mostra "Pausa (dia 1 de 7)" e nenhuma dose hoje.
3. Crie um "Uso eventual" e registre pelo botão da lista: o histórico ganha o registro, e as moedas **não** mudam.

## 4. Reinício, fuso e data

1. Reinicie o aparelho **sem abrir o app**. Um alarme diário marcado para depois do reinício deve tocar.
2. Mude o fuso para outro (ex.: Lisboa) em Configurações > Sistema > Data e hora, sem abrir o app. O alarme deve tocar no mesmo horário **local** do novo fuso.
3. Volte para o fuso automático.

## 5. Widget

1. Adicione o widget à tela inicial. Ele mostra a próxima dose do dia, só de medicamentos com dose prevista hoje.
2. No horário, toque em "Tomei ✓": o app (quando aberto) mostra a dose registrada, sem duplicar, e o lembrete de +1h não aparece.
3. Em um dia sem doses previstas, o widget mostra "Nenhuma dose prevista hoje".

## 6. Ícone e loja

1. Confira o ícone na tela inicial com máscara redonda e quadrada (troque o formato do ícone no launcher, se possível): não pode haver borda branca.
2. Abra a loja nos temas claro e escuro. Compre, use, volte ao gato padrão e remova o acessório.

Anote o modelo do aparelho, a versão do Android e o que falhou.
