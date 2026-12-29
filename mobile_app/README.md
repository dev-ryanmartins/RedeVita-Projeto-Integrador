# RedeVita Mobile

Aplicativo Flutter (Android, iOS, Windows Desktop e Web) do sistema RedeVita, consumindo a API REST do backend Flask com sincronização em tempo real via SSE (`/api/v1/events`).

## API Base URL

Prioridade de resolução:

1. `--dart-define=API_BASE_URL=...` (sempre vence)
2. Web → mesma origem (`''`)
3. Windows/macOS/Linux → `http://127.0.0.1:5000`
4. Android → `http://10.0.2.2:5000` (emulador)
5. iOS → `http://localhost:5000`

## Windows Desktop

Pré-requisito: **Visual Studio 2022** com "Desktop development with C++" e **Modo de Desenvolvedor** do Windows ativado (`start ms-settings:developers`) — necessário para symlinks de plugins.

```bash
cd mobile_app
flutter pub get
flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:5000
# ou build de release:
flutter build windows --release --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

## Android

```bash
flutter run                          # emulador (usa 10.0.2.2:5000 automaticamente)
flutter run --dart-define=API_BASE_URL=http://SEU_IP:5000   # celular físico na mesma rede
flutter build apk --release --dart-define=API_BASE_URL=https://sua-api.up.railway.app
```

## Sincronização em tempo real

O app conecta em `GET /api/v1/events` (SSE com JWT via `?token=`). Qualquer criação/edição/exclusão nos módulos (inventário, doações, pacientes, médicos, farmácias, receitas, reservas, entregas) dispara um evento que atualiza todas as telas abertas automaticamente. A barra fina no topo mostra o status: **Ao vivo** / **Reconectando...** / **Offline**.

Para testar: rode o backend local (`cd backend && FLASK_ENV=development python -c "from main import create_app; app=create_app(); app.run(port=5000, threaded=True)"`), abra o app no Windows e no Android apontando para a mesma API, e altere um medicamento em um deles — o outro atualiza na hora.

## Web (secundário)

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000
flutter build web --release --base-href=/app/   # servido pelo Flask em /app/
```

## Deploy externo (Vercel/Netlify)

`mobile_app/vercel.json` já configura build + rewrite de SPA com `API_BASE_URL` de produção.

## Variáveis de ambiente

- **Vercel**: nenhuma obrigatória (API_BASE_URL vai no buildCommand).
- **Railway**: `CORS_ALLOWED_ORIGINS=https://seu-app.vercel.app` (domínios exatos separados por vírgula).

## Feed comunitário e notificações push (FCM)

O app tem a tela **Feed** (menu Comunidade) consumindo `GET /api/v1/feed` — doações públicas, campanhas e alertas, com filtro opcional por proximidade (`lat`, `lng`, `raio_km`). Publicações são criadas via `POST /api/v1/feed/publicacoes` e disparam evento SSE + push.

**Push (FCM)**: requer projeto Firebase + `flutterfire configure` no app (gera `firebase_options.dart` e configs nativas) e credenciais no backend via `FIREBASE_CREDENTIALS_JSON` ou `FIREBASE_CREDENTIALS_PATH`. Sem Firebase configurado, o app funciona normal — push é simplesmente desativado. No Windows não há FCM; o tempo real continua via SSE.

## Teste multi-rede (dois dispositivos em redes diferentes)

1. Suba o backend acessível publicamente (Railway) ou exponha o local (`ngrok http 5000`).
2. Aponte os dois apps para a URL pública:
   - Android/celular no 4G/5G: `flutter run --dart-define=API_BASE_URL=https://redevita-projeto-integrador-production.up.railway.app` (ou a URL do túnel)
   - Windows no Wi-Fi: `flutter run -d windows --dart-define=API_BASE_URL=https://<mesma-url>`
3. Em um dispositivo, abra **Comunidade → Feed** e toque em **+** para publicar (ou faça uma doação).
4. No outro dispositivo o item aparece no feed instantaneamente (SSE) e, com FCM configurado, chega também como notificação push — tocar na notificação atualiza as telas.

## Checklist de aceitação — resiliência e privacidade

- [ ] **4G/5G vs Wi-Fi**: publicação feita no celular (4G/5G) aparece no feed do Windows (outro Wi-Fi) em tempo real via SSE, sem contato salvo — ambos apontando para a mesma `API_BASE_URL` pública.
- [ ] **Queda de rede**: com o app sem sinal, uma publicação fica na fila local (badge âmbar "N publicações pendentes" no topo); ao voltar o sinal ela é enviada automaticamente com `Idempotency-Key` — sem duplicar mesmo em timeout.
- [ ] **Sessão**: token JWT renovado silenciosamente via `POST /api/v1/auth/refresh` quando expira (janela de 24h) — SSE e chamadas retomam sem novo login.
- [ ] **Push/permissões**: Android 13+ solicita `POST_NOTIFICATIONS` antes de registrar o token FCM; tokens inválidos são desativados no backend no envio; Windows recebe notificação local do sistema em eventos de tempo real.
- [ ] **LGPD**: `GET /api/v1/feed` retorna apenas dados públicos/aproximados — autor mascarado ("Ana A."), sem CPF, e-mail, receita ou endereço exato; feed paginado (`pagina`, `limite`, `total`, `paginas`) e com filtro geográfico (`lat`, `lng`, `raio_km`).
- [ ] **Moderação**: publicações podem ser denunciadas (`POST /api/v1/feed/<tipo>/<id>/denunciar`, oculta automática a partir de 3 denúncias) e ocultadas pelo autor/admin (`.../ocultar`).
- [ ] **Regressão**: `flutter analyze` sem erros e `pytest` passando sem falhas.
