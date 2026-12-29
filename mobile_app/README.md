# RedeVita Mobile

Aplicativo Flutter (Android, iOS e Web) do sistema RedeVita, consumindo a API REST do backend Flask.

## 1. Desenvolvimento rápido (hot reload)

```bash
cd mobile_app
flutter pub get
flutter run -d chrome
```

No Web o app usa caminho relativo por padrão — se o `flutter run` servir numa porta diferente do Flask, aponte a API explicitamente:

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000
```

No emulador Android o padrão já é `http://10.0.2.2:5000` (localhost da máquina host).

## 2. Servido pelo próprio Flask em `/app/`

Compila com base-href dedicada e o Flask serve `mobile_app/build/web`:

```bash
flutter build web --release --base-href=/app/
```

Depois acesse `http://localhost:5000/app/` (ou `https://seu-dominio.up.railway.app/app/`).
Sem build prévio, `/app/` retorna um JSON 404 amigável e o restante do sistema continua intacto.

## 3. Publicação externa (Vercel/Netlify)

O `mobile_app/vercel.json` já traz o buildCommand completo (baixa o Flutter SDK estável, roda `pub get` e `flutter build web --release --base-href=/ --dart-define=API_BASE_URL=https://redevita-projeto-integrador-production.up.railway.app`) e o rewrite de SPA. `mobile_app/web/_redirects` cobre Netlify.

Na Vercel: crie o projeto apontando para este repositório e configure **Root Directory = `mobile_app`**. O `API_BASE_URL` de produção já está embutido no buildCommand; para outro backend, ajuste o valor ali ou sobrescreva via variável de ambiente do projeto.

Deploy na Netlify: publique o diretório `mobile_app/build/web` após rodar `flutter build web --release --base-href=/ --dart-define=API_BASE_URL=https://redevita-projeto-integrador-production.up.railway.app`.

## Variáveis de ambiente

- **Vercel** (opcional): nenhuma obrigatória — `API_BASE_URL` já vai no buildCommand. Para trocar o backend, edite o `--dart-define` em `vercel.json`.
- **Railway** (backend): `CORS_ALLOWED_ORIGINS=https://seu-app.vercel.app` (domínios exatos separados por vírgula; cada preview da Vercel tem domínio próprio, liste os que usar). Sem a variável, o servidor reflete qualquer `Origin` — ok só em desenvolvimento.

## CORS

Em desenvolvimento o Flask reflete qualquer `Origin` nas rotas `/api/*`.
Em produção, restrinja com a variável de ambiente:

```
CORS_ALLOWED_ORIGINS=https://seu-app.vercel.app,https://seu-dominio.com
```

## Build Android/iOS

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://sua-api.up.railway.app
flutter build ios --release --dart-define=API_BASE_URL=https://sua-api.up.railway.app
```
