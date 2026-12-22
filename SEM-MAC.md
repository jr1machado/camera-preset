# Sem Mac: como compilar e instalar o CameraPresets

Você não precisa ter um Mac; precisa de um Mac por alguns minutos a cada
build — e isso a nuvem aluga. O código Swift não muda em nenhum caminho.
O que muda é custo, validade da instalação e trabalho manual.

## Caminho A — US$ 0: GitHub Actions + SideStore

1. Suba esta pasta para um repositório seu no GitHub (privado serve).
2. A cada push, o workflow compila o app num Mac do GitHub e aponta
   qualquer erro de Swift — sem conta Apple nenhuma.
3. Rode manualmente o trabalho `ipa-sem-assinatura` e baixe o `.ipa`.
4. Instale com o SideStore, que assina com seu Apple ID gratuito.
   A configuração inicial do SideStore pede um computador
   (Windows, Linux ou Mac) uma única vez; depois ele renova a
   assinatura no próprio iPhone.
5. Limites da conta gratuita: instalação expira em 7 dias (renovar é um
   toque no SideStore), máximo de 3 apps assim no aparelho.

Bom para validar já, sem gastar. O preço é a renovação semanal.

## Caminho B — US$ 99/ano: Apple Developer + nuvem + TestFlight (recomendado)

1. Assine o Apple Developer Program (US$ 99/ano, preço local na
   inscrição). Não obriga a publicar na App Store.
2. Pelo navegador, crie o app no App Store Connect com o bundle id
   `com.ricardomachado.camerapresets` e uma chave da App Store Connect
   API (Users and Access → Integrations). Guarde o arquivo `.p8` —
   ele só baixa uma vez. Para assinatura gerenciada na nuvem pelo
   GitHub Actions, dê à chave acesso amplo (Admin); no Codemagic,
   App Manager costuma bastar porque ele gera o certificado.
3. Escolha o compilador em nuvem:
   - **Codemagic** (mais simples): conecte o repositório, cadastre a
     chave com o nome `Codemagic`, crie o grupo interno `Internos` no
     TestFlight e aperte Start build. O `codemagic.yaml` já está aqui.
     Plano pessoal: 250 minutos de Mac mini M2/mês grátis (desde 16/12/2026) — sobra para dezenas
     de builds deste app.
   - **GitHub Actions** (você já usa GitHub): cadastre os secrets
     `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` e rode
     o trabalho `testflight`. Repositório público compila grátis;
     privado consome a cota gratuita com multiplicador de Mac.
4. O build cai no TestFlight; você instala pelo app TestFlight, como
   qualquer app. Cada build vale 90 dias — antes de expirar, rode um
   build novo (ou a cada atualização do app, o que vier primeiro).

Sem renovação semanal, sem computador, atualizações por push.

## O que eu não recomendo para você

- **Xcode Cloud**: incluído no programa pago (25 h/mês), mas a
  configuração inicial exige abrir o Xcode num Mac. Sem Mac, ele não
  destrava o primeiro passo.
- **Alugar Mac na nuvem** (a partir de ~US$ 4–5/dia ou ~US$ 36/mês):
  serve para mexer no Xcode com tela, mas o Mac alugado não alcança seu
  iPhone fisicamente — você continuaria precisando de TestFlight ou
  sideload para instalar. Para só compilar, CI é mais barato e simples.
- **Comprar um Mac mini usado**: só faz sentido se os projetos iOS
  virarem rotina (este app, teleprompter nativo etc.). Não é pré-requisito.

## Minha sugestão de sequência

1. Hoje, de graça: repositório no GitHub → compilação automática valida
   o código; `.ipa` + SideStore coloca o app no seu iPhone para o
   primeiro teste fotográfico (se você tiver um PC para a configuração
   inicial do SideStore).
2. Se o app entrar na sua rotina: Apple Developer Program + Codemagic
   → TestFlight, e a renovação semanal some da sua vida.

Segredos (chave `.p8`, IDs) nunca vão para o repositório nem para o
chat: só nos secrets do GitHub ou nas integrações do Codemagic.
