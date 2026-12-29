# RedeVita Mobile

Aplicativo Flutter (Android, iOS e Web) do sistema RedeVita, consumindo a API REST do backend Flask.

## Configuração da API

Por padrão o app aponta para `http://localhost:5000`. Para apontar para outro servidor (ex.: Railway em produção):

```bash
flutter run --dart-define=API_BASE_URL=https://sua-api.up.railway.app
flutter build web --dart-define=API_BASE_URL=https://sua-api.up.railway.app
```

## Rodando

```bash
cd mobile_app
flutter pub get

# Android (emulador/dispositivo)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000

# Web
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000

# iOS (macOS)
flutter run --dart-define=API_BASE_URL=http://localhost:5000
```

> Emulador Android: use `http://10.0.2.2:5000` para alcançar o `localhost` da máquina host.
> Dispositivo físico na mesma rede: use o IP da máquina, ex.: `http://192.168.x.x:5000`.

## Build

```bash
flutter build apk --dart-define=API_BASE_URL=https://sua-api.up.railway.app
flutter build web --dart-define=API_BASE_URL=https://sua-api.up.railway.app
```

## Estrutura

- `lib/core/` — tema RedeVita, ApiClient (Dio + JWT), AuthController, providers, router
- `lib/shared/widgets/` — AppShell (sidebar/drawer + bottom nav), badges, cards, inputs, modais
- `lib/features/` — dashboard, inventário, doações, pacientes, médicos, farmácias, prescrições, reservas, mapa, busca, admin
