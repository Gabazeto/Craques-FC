# CraqueFC

Monorepo oficial do **CraqueFC** — Fantasy Game de Futebol (Android, iOS e Web responsiva) integrado ao Supabase e à API-Football (Brasileirão Série A).

---

## Estrutura do Monorepo

```text
CraqueFC/
├── .github/workflows/       # CI para Flutter e Backend TypeScript
├── backend/                 # Supabase SQL + Sync API-Football + Worker ao Vivo
│   ├── supabase_schema.sql  # Schema completo PostgreSQL + RLS + Realtime + sponsors
│   ├── supabase_seed.sql    # Seed inicial (clubes Série A, ligas e patrocinadores)
│   ├── syncPlayers.ts       # Re-export do sincronizador de clubes/elencos/fotos
│   ├── scoringEngine.ts     # Re-export da tabela configurável de scouts
│   ├── .env.example         # API_FOOTBALL_KEY, SUPABASE_URL, SUPABASE_SERVICE_KEY, LEAGUE_ID=71
│   ├── package.json
│   ├── tsconfig.json
│   └── src/
│       ├── types.ts
│       ├── syncPlayers.ts   # Importa os 20 clubes e fotos reais (/teams + /players/squads)
│       ├── scoringEngine.ts # Motor de scouts (GOL +8, A +5, DS +1.5, DE +3, SG +5, CA -1, CV -3, GS -1)
│       ├── apiFootballClient.ts
│       ├── supabaseClient.ts
│       └── worker.ts        # Worker de coleta e atualização em tempo real (player_round_stats)
└── frontend/                # App Flutter (Android, iOS e Web)
    ├── pubspec.yaml         # flutter_riverpod, supabase_flutter, cached_network_image
    ├── .env.example         # SUPABASE_URL e SUPABASE_ANON_KEY (opcional; fallback automático ativo)
    └── lib/
        ├── main.dart
        ├── app_shell.dart   # Cabeçalho fixo (4 métricas) + navegação responsiva
        ├── core/            # Tema claro vibrante (#F1F5F9, #1D4ED8, #16A34A, #F59E0B, #EF4444) e PlayerCard
        ├── data/            # Modelos, SupabaseBackendService e fallback Série A
        └── features/
            ├── lineup/      # Meu Time (gramado iluminado, 4-3-3/4-4-2/3-5-2, Capitão 2x, Boosts)
            ├── market/      # Mercado de Atletas (dados reais + filtros + validação de saldo/vagas)
            ├── live_scores/ # Ao Vivo (Supabase Realtime em player_round_stats + scouts)
            └── leagues/     # Ligas Patrocinadas + Minhas Ligas + convite
```

---

## Como Executar

### 1. Banco de Dados (Supabase)
1. Crie um projeto no [Supabase](https://supabase.com).
2. Execute [`backend/supabase_schema.sql`](backend/supabase_schema.sql) no **SQL Editor**.
3. (Opcional) Execute [`backend/supabase_seed.sql`](backend/supabase_seed.sql) para dados iniciais.

### 2. Backend — Sincronizar Elencos e Rodar Worker ao Vivo
```bash
cd backend
cp .env.example .env
# Preencha API_FOOTBALL_KEY, SUPABASE_URL e SUPABASE_SERVICE_KEY
npm install
npm run sync   # Sincroniza os 20 clubes e fotos reais da Série A (pausa de 1.5s entre clubes)
npm run test   # Executa testes do scoringEngine
npm run dev    # Inicia o worker de pontuação em tempo real
```

### 3. Frontend (Flutter)
Se você não passar as chaves do Supabase, o app inicia automaticamente em **modo fallback** com elenco realista do Brasileirão Série A e fotos válidas para preview imediato.

```bash
cd frontend
flutter pub get
flutter analyze
flutter test

# Preview imediato (fallback automático):
flutter run -d edge

# Conectado ao Supabase real:
flutter run -d edge --dart-define=SUPABASE_URL=https://seu-projeto.supabase.co --dart-define=SUPABASE_ANON_KEY=sua-anon-key
```

---

## Hospedagem Gratuita no GitHub Pages (Web + PWA)

O repositório já está pronto com deploy automático via GitHub Actions:
- [`.github/workflows/deploy.yml`](.github/workflows/deploy.yml): compila `frontend/` para Web (`flutter build web --release`) com `--base-href` dinâmico e publica no **GitHub Pages** a cada `push` na branch `main`.
- [`.github/workflows/sync_players.yml`](.github/workflows/sync_players.yml): sincroniza elencos e fotos reais via `backend/syncPlayers.ts` diariamente às 09:00 UTC ou manualmente na aba **Actions**.
- [`atualizar_site.bat`](atualizar_site.bat): script Windows para fazer `git add .`, `git commit`, `git push origin main` e abrir o Actions + Site Online no navegador.

### Passo a passo para ativar:
1. No repositório do GitHub, acesse **Settings → Pages → Build and deployment → Source** e selecione **GitHub Actions**.
2. Em **Settings → Secrets and variables → Actions → Repository secrets**, cadastre:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
   - `SUPABASE_SERVICE_KEY`
   - `API_FOOTBALL_KEY`
3. Faça `push` na branch `main` (ou clique duas vezes em [`atualizar_site.bat`](atualizar_site.bat)).
4. Também é possível sincronizar o Gauchão 2027 direto pelo site online entrando no **Painel do Editor → Publicação & Site Online**.
