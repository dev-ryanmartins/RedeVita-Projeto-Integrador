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
