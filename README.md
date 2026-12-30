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

## Configuração do Firebase & Google Sign-In

O projeto Firebase (`chromatic-vista-h3zd3`, plano gratuito Starter Tier) e o **Google Sign-In** já foram provisionados e conectados neste repositório:

- **Apps registrados:**
  - Android (`com.locaidrive.loc_ai_drive`) → [android/app/google-services.json](android/app/google-services.json)
  - iOS (`com.locaidrive.locAiDrive`) → [ios/Runner/GoogleService-Info.plist](ios/Runner/GoogleService-Info.plist) + `GIDClientID` e `CFBundleURLTypes` configurados em [ios/Runner/Info.plist](ios/Runner/Info.plist)
  - Web → [firebase-applet-config.json](firebase-applet-config.json)
- **Web OAuth Client ID (`serverClientId`):** já definido como padrão em [lib/services/google_drive_service.dart](lib/services/google_drive_service.dart).
- **SHA-1 / SHA-256 (Android):** as impressões digitais já cadastradas na sua conta foram registradas automaticamente no app **LocAI Drive Android** (`com.locaidrive.loc_ai_drive`), o [android/app/google-services.json](android/app/google-services.json) foi atualizado com os 2 clientes OAuth Android e o plugin Gradle `com.google.gms.google-services` está ativo em [android/settings.gradle.kts](android/settings.gradle.kts) e [android/app/build.gradle.kts](android/app/build.gradle.kts).
- **Google Drive API & Firebase Auth:** pré-habilitados no projeto.

### Novo computador ou nova keystore de release (opcional)

Só é necessário adicionar outra impressão digital se você compilar em uma máquina nova ou com uma keystore de produção diferente:

1. Gere o SHA-1 da nova máquina/keystore:
   ```bash
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
   ```
2. Cole o novo SHA-1 nas configurações do app **LocAI Drive Android** no [Firebase Console](https://console.firebase.google.com/project/chromatic-vista-h3zd3/settings/general?utm_source=antigravity) e atualize `android/app/google-services.json`.

### Opcional: sobrescrever IDs com `--dart-define`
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
