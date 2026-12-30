# LocAI Drive

Aplicativo Flutter para visualizar sua localização em tempo real no mapa e salvá-la automaticamente no **Google Drive** (a cada **1 hora** por padrão, ou em qualquer intervalo configurável a partir de 15 minutos) em formatos otimizados para consumo por **modelos de IA** (Gemini, ChatGPT, Claude, NotebookLM, agentes MCP, n8n, Zapier, etc.).

## Funcionalidades

- **Mapa Interativo (`Mapa`)**: visualização da sua posição atual com círculo de precisão GPS, rastro dos últimos pontos salvos, barra de status do agendamento e botão de captura rápida (com nota opcional de contexto).
- **Histórico & Contexto IA (`Histórico & IA`)**: lista filtrável de registros (`Todos`, `Pendentes`, `Sincronizados`), edição de notas de contexto, exclusão individual, sincronização manual e tela **"Pré-visualizar Contexto IA"** com abas para copiar qualquer um dos 3 arquivos.
- **Configurações (`Configurações`)**:
  - Conexão com conta Google e escolha da pasta no Drive (`AI_Location_Context` por padrão).
  - Agendamento em segundo plano via WorkManager (`15 min`, `30 min`, `1 hora`, `2 horas`, `4 horas`, `6 horas`, `12 horas`, `24 horas` ou intervalo personalizado ≥ 15 min).
  - Opção de envio apenas via Wi-Fi e filtro de distância mínima (`0m` para sempre registrar o heartbeat periódico).
  - Escolha individual dos formatos exportados, limite de registros no Markdown e rótulo do dispositivo.
  - Atalho para conceder permissão **"Permitir o tempo todo"** e dicas de otimização de bateria.

---

## Arquivos Gerados no Google Drive

Dentro da pasta configurada (padrão: `AI_Location_Context`), o app cria e atualiza até 3 arquivos (usando o escopo mínimo `drive.file`):

| Arquivo | Formato | Melhor uso com IA |
| --- | --- | --- |
| `current_location.json` | JSON estruturado | APIs, agentes, automações (n8n/Make) e consultas pontuais |
| `location_history.jsonl` | NDJSON cronológico (1 JSON por linha) | Análises de deslocamento, scripts Python e pipelines de dados |
| `location_summary.md` | Markdown com frontmatter YAML | **Gemini**, **ChatGPT**, **Claude** e **NotebookLM** |

### Exemplo de uso com modelos de IA

- **Gemini / NotebookLM:** conecte ou anexe o arquivo `location_summary.md` diretamente do seu Google Drive e pergunte: *"Com base na minha última localização em `location_summary.md`, o que há de bom para almoçar perto de mim agora?"*
- **ChatGPT / Claude / Agentes:** leia `current_location.json` via integração do Google Drive ou MCP e instrua o modelo a verificar sempre o campo `updated_at_utc` antes de assumir que você ainda está no local.

---

## Configuração do Google Cloud Console (OAuth 2.0)

Para que o login com o Google e o envio ao Google Drive funcionem no seu dispositivo:

1. Acesse o [Google Cloud Console](https://console.cloud.google.com/) e crie ou selecione um projeto.
2. Em **APIs e Serviços > Biblioteca**, ative a **Google Drive API**.
3. Em **Tela de permissão OAuth** (OAuth consent screen):
   - Configure o tipo de usuário (**Externo** para conta pessoal Gmail).
   - Adicione o escopo `https://www.googleapis.com/auth/drive.file`.
   - Em modo de teste, adicione seu próprio e-mail em **Usuários de teste**.
4. Crie as credenciais em **APIs e Serviços > Credenciais > Criar credenciais > ID do cliente OAuth**:

### Android
- **Tipo de aplicativo:** Android
- **Nome do pacote:** `com.locaidrive.loc_ai_drive`
- **Impressão digital SHA-1:** gere a chave de debug com:
  ```bash
  keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
  ```
  *(Para release, use o SHA-1 da sua keystore de produção.)*

### iOS
- **Tipo de aplicativo:** iOS
- **Bundle ID:** `com.locaidrive.locAiDrive` (ou o definido no Xcode em `Runner.xcodeproj`).
- Copie o `Client ID` e o `REVERSED_CLIENT_ID` e descomente o bloco `GIDClientID` / `CFBundleURLTypes` em `ios/Runner/Info.plist`.

### Opcional: `--dart-define`
Se preferir informar explicitamente o Client ID (ou usar `serverClientId` em plataformas que exigem):

```bash
flutter run \
  --dart-define=GOOGLE_CLIENT_ID=SEU_CLIENT_ID.apps.googleusercontent.com \
  --dart-define=GOOGLE_SERVER_CLIENT_ID=SEU_WEB_CLIENT_ID.apps.googleusercontent.com
```

---

## Como Executar e Gerar o APK

```bash
cd loc_ai_drive
flutter pub get

# Executar em dispositivo conectado
flutter run

# Análise estática e testes
flutter analyze
flutter test

# Gerar APK de debug
flutter build apk --debug

# Gerar APK de release
flutter build apk --release
```

O APK de debug será gerado em `build/app/outputs/flutter-apk/app-debug.apk`.

---

## Dicas para Funcionamento em Segundo Plano

- **Android:** o intervalo mínimo garantido pelo WorkManager é de **15 minutos**. Para evitar atrasos causados pelo modo Doze, desative a otimização de bateria em **Configurações > Apps > LocAI Drive > Bateria > Sem restrições** e selecione **Permitir o tempo todo** na permissão de localização.
- **iOS:** o sistema agenda tarefas em segundo plano (`BGTaskScheduler`) de acordo com padrões de uso e bateria; a execução não é garantida no minuto exato.
- **Sessão expirada:** caso o envio automático em segundo plano falhe por expiração do token, os pontos continuam salvos localmente como **Pendentes** e serão reenviados assim que você abrir o app e sincronizar novamente.
