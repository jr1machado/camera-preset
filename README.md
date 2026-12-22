# CameraPresets — prova de conceito nativa (iOS)

App pessoal de câmera com presets, em Swift + SwiftUI + AVFoundation.
Interface validada antes no protótipo web; aqui os parâmetros são reais:
obturador, ISO, compensação EV, balanço de branco e lente da câmera do
seu iPhone. Sem servidor, sem conta, sem App Store.

## O que esta versão faz

- Preview real da câmera, toque para focar/expor no ponto.
- 7 presets: Dia de sol, Sombra e interior, Congelar movimento,
  Veículos borrados, Panning, Rastros da cidade, Retrato com desfoque.
- Presets adaptativos: obturador-alvo com ISO calculado pela fotometria
  e limitado ao teto do preset e ao hardware da lente.
- Ajustes finos (obturador, ISO, EV, temperatura de cor, lente),
  "Mais claro/escuro" e "Mais/menos movimento" num toque.
- Salvar ajustes como preset com nome amigável; favoritar, duplicar,
  renomear e excluir (toque longo no preset); exportar em JSON.
- Foto salva direto no Fotos. Com exposição manual, usa
  `photoQualityPrioritization = .speed` para o sistema não sobrescrever
  seu ISO/obturador em cena escura.

Ainda não (próximas fases): empilhamento de quadros para rastros de luz
longos, desfoque computacional de retrato, importar presets, RAW/ProRAW.

## Como instalar no seu iPhone (com Mac)

1. Descompacte o zip e abra `CameraPresets.xcodeproj` no Xcode.
2. Selecione o target **CameraPresets** → aba **Signing & Capabilities**
   → marque *Automatically manage signing* e escolha seu **Personal Team**
   (sua conta Apple gratuita; entre com ela em Xcode → Settings →
   Apple Accounts, se ainda não entrou).
3. Se o Xcode reclamar do Bundle Identifier, troque
   `com.ricardomachado.camerapresets` por algo único seu.
4. Conecte o iPhone (cabo ou Wi-Fi), selecione ele como destino e
   aperte **Run** (▶). Na primeira vez, o iPhone pode pedir para ativar
   o Modo de Desenvolvedor (Ajustes → Privacidade e Segurança) e para
   confiar no certificado (Ajustes → Geral → VPN e Gerenciamento de
   Dispositivo).
5. Autorize câmera e Fotos quando o app pedir.

Conta gratuita: o app expira em **7 dias** — é só apertar Run de novo
para renovar. Com o Apple Developer Program (US$ 99/ano), o perfil dura
até 1 ano e dá para usar TestFlight, sem publicar na loja.

## Se o projeto não abrir no seu Xcode

Crie um projeto novo (File → New → Project → iOS → App, SwiftUI,
nome CameraPresets), apague o `ContentView.swift` gerado e arraste para
dentro dele os 5 arquivos `.swift` da pasta `CameraPresets/` deste zip.
Depois, no target → Info, adicione as chaves de privacidade
`NSCameraUsageDescription` e `NSPhotoLibraryAddUsageDescription`.
O resto (assinatura e Run) é igual ao passo a passo acima.

## Sem Mac?

Não há caminho oficial simples para instalar app nativo sem compilar num
Mac. Opções reais: Mac emprestado, Mac na nuvem por hora, ou conta paga
de desenvolvedor + build em nuvem + TestFlight. Me diga qual é o seu
caso que eu adapto o caminho — e o modelo do iPhone, para calibrar
lentes e limites (telefoto, exposição máxima) ao seu aparelho.

## Roteiro de teste (5 minutos)

1. Dia de sol na rua: céu preservado, sem estourar?
2. Veículos borrados numa avenida: borrão visível com o iPhone apoiado?
3. Congelar movimento: obturador perto de 1/1000 no mostrador?
4. Salve um preset seu ("Noite na Paulista"), feche e reabra o app:
   ele continua lá?
5. Foto no Fotos com a qualidade esperada?

Me mande o resultado (e qualquer erro do Xcode, com print) que eu
corrijo e sigo para a fase dos rastros de luz.

## Build sem Mac (GitHub Actions)

Cada push na `main` compila o app e gera o artefato
`CameraPresets-unsigned-ipa` (arquivo .ipa sem assinatura) na execução
do workflow, para baixar e instalar pelo SideStore com Apple ID
gratuito (validade de 7 dias, renovável no aparelho).
