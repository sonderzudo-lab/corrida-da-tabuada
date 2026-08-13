# Corrida da Tabuada

Jogo para crianças praticarem a tabuada de multiplicação. Duas versões que
compartilham a mesma lógica de ensino:

- **`web/`** — jogo de corrida em pista 3D, roda direto no navegador. Sem build,
  sem dependência, um arquivo só.
- **`src/`** — mapa em Roblox (Luau), servidor autoritativo.

## A ideia

Uma pista sem fim dividida em portões. Cada portão tem três portas, cada uma
com um número, e a conta flutuando em cima (`7 × 8`). A criança atravessa a
porta com o resultado certo.

## O que faz o jogo ensinar em vez de virar chute

Duas decisões carregam o projeto inteiro:

**Os distratores são os erros que a criança realmente comete.** Se as opções
para `7 × 8` fossem `56, 91, 12`, ela acerta por eliminação sem calcular nada.
São geradas em camadas de plausibilidade — primeiro a linha e a coluna vizinhas
da tabuada (`a×(b±1)` e `(a±1)×b`, de longe o erro mais comum), depois confusão
com a soma e inversão de dígitos, depois erro de dezena. E há sempre um
distrator abaixo e um acima da resposta, senão "chutar no maior" vira estratégia
vencedora.

**Errar mostra a conta resolvida.** Com três portas, errar duas vezes garantiria
o acerto por eliminação. O que impede isso é `7 × 8 = 56` aparecer grande na
tela no instante do erro — a criança volta tendo lido a resposta, então a
segunda tentativa é repetição, não chute. O erro fica mais tempo na tela que o
acerto, de propósito.

## Versão web

`web/index.html` — abrir no navegador e jogar.

- Pista em perspectiva desenhada em canvas 2D (sem biblioteca 3D)
- Modos: Normal (3 vidas), Sobrevivência (1 vida, pontos em dobro) e Treino
  (sem vidas, sem aumento de velocidade)
- Poderes pelo caminho: escudo, câmera lenta, pontos ×2, vida extra
- Skins de corredor, de portão e de fonte dos números
- Temas Dia / Noite / Giz e **modo daltonismo** (paleta Okabe–Ito; cor nunca
  aparece sozinha, sempre com símbolo e palavra)
- Som e música sintetizados com Web Audio, sem nenhum arquivo de áudio
- Placar guardado no aparelho (`localStorage`) — não é placar de turma

A velocidade sobe com os acertos até um teto. `VEL_GANHO` e `VEL_TETO` no topo
do script são o botão de dificuldade do jogo inteiro.

## Versão Roblox

`src/` segue o layout do Rojo (`shared/`, `server/`, `client/`).

O servidor é a autoridade: o cliente nunca envia "acertei", só recebe o
resultado já decidido. Não existe RemoteEvent de cliente para servidor no fluxo
de resposta, de propósito.

| Módulo | Papel |
|---|---|
| `shared/QuestionGenerator` | geração das perguntas e dos distratores |
| `shared/QuestionBank` | dono da pergunta de cada segmento |
| `server/Services/GateService` | valida o toque nas portas |
| `server/Services/ProgressService` | estado de cada jogador |
| `server/Services/DataService` | persistência, com falha degradando sem apagar progresso |
| `client/Controllers/FeedbackController` | o momento da resposta |

`QuestionBank` existe como módulo separado por um motivo concreto: o
`TrackBuilder` precisa dos números para pintar as portas e o `GateService`
precisa da resposta certa para validar. Se qualquer um dos dois fosse o dono, o
outro teria que requerê-lo e o require ficaria circular.

## Licença

MIT.
