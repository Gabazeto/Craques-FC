-- =============================================================================
-- CraqueFC - Supabase PostgreSQL Schema Completo
-- Execute este arquivo no SQL Editor do Supabase.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- -----------------------------------------------------------------------------
-- 1. Tipos Enumerados (Enums)
-- -----------------------------------------------------------------------------
DO $$ BEGIN
  CREATE TYPE player_position_enum AS ENUM (
    'GOL',
    'LAT',
    'ZAG',
    'MEI',
    'ATA',
    'TEC'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE player_status_enum AS ENUM (
    'provavel',
    'duvida',
    'suspenso',
    'machucado',
    'nulo',
    'transferido'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER TYPE player_status_enum ADD VALUE IF NOT EXISTS 'transferido';
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE round_status_enum AS ENUM (
    'aberta',
    'em_andamento',
    'encerrada'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE tactical_formation_enum AS ENUM (
    '4-3-3',
    '4-4-2',
    '3-5-2'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE league_type_enum AS ENUM (
    'geral',
    'privada',
    'patrocinada'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  CREATE TYPE sponsor_placement_enum AS ENUM (
    'campo_topo',
    'campo_base',
    'boost',
    'liga'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- -----------------------------------------------------------------------------
-- 2. Tabelas Principais
-- -----------------------------------------------------------------------------

-- Usuários / Cartoleiros (vinculados ao auth.users do Supabase)
CREATE TABLE IF NOT EXISTS public.users (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nome TEXT NOT NULL,
  nome_time TEXT NOT NULL UNIQUE,
  patrimonio NUMERIC(10, 2) NOT NULL DEFAULT 100.00 CHECK (patrimonio >= 0),
  is_vip BOOLEAN NOT NULL DEFAULT FALSE,
  role VARCHAR(20) NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'editor', 'admin')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Campeonatos / Competições (ex: Gauchão 2027, Brasileirão Série A)
CREATE TABLE IF NOT EXISTS public.competitions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  api_league_id INTEGER NOT NULL,
  nome TEXT NOT NULL,
  temporada INTEGER NOT NULL,
  ativo BOOLEAN NOT NULL DEFAULT TRUE,
  em_teste BOOLEAN NOT NULL DEFAULT FALSE,
  CONSTRAINT uq_competition_league_season UNIQUE (api_league_id, temporada)
);

-- Clubes (vinculados ao campeonato ativo via competition_id)
CREATE TABLE IF NOT EXISTS public.clubs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  competition_id UUID REFERENCES public.competitions(id) ON DELETE CASCADE,
  api_external_id INTEGER UNIQUE,
  nome TEXT NOT NULL UNIQUE,
  sigla VARCHAR(5) NOT NULL UNIQUE,
  logo_url TEXT,
  cor_primaria VARCHAR(7) NOT NULL DEFAULT '#1D4ED8' CHECK (cor_primaria ~ '^#[0-9A-Fa-f]{6}$'),
  cor_secundaria VARCHAR(7) NOT NULL DEFAULT '#FFFFFF' CHECK (cor_secundaria ~ '^#[0-9A-Fa-f]{6}$')
);

-- Jogadores e Técnicos (com foto real vinda da API-Football / TheSportsDB)
CREATE TABLE IF NOT EXISTS public.players (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  api_external_id INTEGER UNIQUE,
  nome TEXT NOT NULL,
  posicao player_position_enum NOT NULL,
  club_id UUID NOT NULL REFERENCES public.clubs(id) ON DELETE RESTRICT,
  photo_url TEXT NOT NULL,
  preco NUMERIC(8, 2) NOT NULL DEFAULT 5.00 CHECK (preco >= 1.00),
  media_pontos NUMERIC(6, 2) NOT NULL DEFAULT 0.00,
  ultima_pontuacao NUMERIC(6, 2) NOT NULL DEFAULT 0.00,
  status player_status_enum NOT NULL DEFAULT 'provavel',
  em_alta BOOLEAN NOT NULL DEFAULT FALSE,
  ativo BOOLEAN NOT NULL DEFAULT TRUE,
  ultima_atualizacao TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.players
  ADD COLUMN IF NOT EXISTS ativo BOOLEAN NOT NULL DEFAULT TRUE;

ALTER TABLE public.players
  ADD COLUMN IF NOT EXISTS ultima_atualizacao TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Rodadas do Campeonato
CREATE TABLE IF NOT EXISTS public.rounds (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  competition_id UUID REFERENCES public.competitions(id) ON DELETE CASCADE,
  numero INTEGER NOT NULL CHECK (numero > 0),
  status round_status_enum NOT NULL DEFAULT 'aberta',
  data_fechamento TIMESTAMPTZ NOT NULL,
  CONSTRAINT uq_round_competition_numero UNIQUE (competition_id, numero)
);

-- Escalações dos Usuários por Rodada
CREATE TABLE IF NOT EXISTS public.lineups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  round_id UUID NOT NULL REFERENCES public.rounds(id) ON DELETE CASCADE,
  esquema_tatico tactical_formation_enum NOT NULL DEFAULT '4-3-3',
  captain_player_id UUID REFERENCES public.players(id) ON DELETE SET NULL,
  boost_ativo TEXT,
  CONSTRAINT uq_lineup_user_round UNIQUE (user_id, round_id)
);

-- Jogadores Escalados em cada Lineup (11 titulares + 1 técnico = máx 12)
CREATE TABLE IF NOT EXISTS public.lineup_players (
  lineup_id UUID NOT NULL REFERENCES public.lineups(id) ON DELETE CASCADE,
  player_id UUID NOT NULL REFERENCES public.players(id) ON DELETE RESTRICT,
  posicao_slot VARCHAR(10) NOT NULL,
  PRIMARY KEY (lineup_id, player_id),
  CONSTRAINT uq_lineup_slot UNIQUE (lineup_id, posicao_slot)
);

-- Estatísticas e Scouts por Jogador em cada Rodada
CREATE TABLE IF NOT EXISTS public.player_round_stats (
  round_id UUID NOT NULL REFERENCES public.rounds(id) ON DELETE CASCADE,
  player_id UUID NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  gols INTEGER NOT NULL DEFAULT 0 CHECK (gols >= 0),
  assistencias INTEGER NOT NULL DEFAULT 0 CHECK (assistencias >= 0),
  desarmes INTEGER NOT NULL DEFAULT 0 CHECK (desarmes >= 0),
  defesas_dificeis INTEGER NOT NULL DEFAULT 0 CHECK (defesas_dificeis >= 0),
  saldo_gols INTEGER NOT NULL DEFAULT 0 CHECK (saldo_gols >= 0),
  cartao_amarelo INTEGER NOT NULL DEFAULT 0 CHECK (cartao_amarelo >= 0),
  cartao_vermelho INTEGER NOT NULL DEFAULT 0 CHECK (cartao_vermelho >= 0),
  gols_sofridos INTEGER NOT NULL DEFAULT 0 CHECK (gols_sofridos >= 0),
  pontuacao_total NUMERIC(7, 2) NOT NULL DEFAULT 0.00,
  PRIMARY KEY (round_id, player_id)
);

-- Ligas (Geral, Privadas e Patrocinadas)
CREATE TABLE IF NOT EXISTS public.leagues (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  competition_id UUID REFERENCES public.competitions(id) ON DELETE CASCADE,
  nome TEXT NOT NULL,
  tipo league_type_enum NOT NULL DEFAULT 'privada',
  patrocinador_nome TEXT,
  patrocinador_banner_url TEXT,
  premiacao_texto TEXT,
  codigo_convite VARCHAR(16) UNIQUE
);

-- Membros das Ligas (tabela auxiliar para ranking e convites)
CREATE TABLE IF NOT EXISTS public.league_members (
  league_id UUID NOT NULL REFERENCES public.leagues(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (league_id, user_id)
);

-- Patrocinadores Dinâmicos (campo, boosts e ligas sem exigir atualização nas lojas)
CREATE TABLE IF NOT EXISTS public.sponsors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nome TEXT NOT NULL,
  banner_url TEXT NOT NULL,
  link_destino TEXT NOT NULL,
  local_exibicao sponsor_placement_enum NOT NULL,
  ativo BOOLEAN NOT NULL DEFAULT TRUE
);

-- -----------------------------------------------------------------------------
-- 3. Índices de Performance
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_competitions_ativo ON public.competitions(ativo);
CREATE INDEX IF NOT EXISTS idx_clubs_competition ON public.clubs(competition_id);
CREATE INDEX IF NOT EXISTS idx_clubs_api_ext ON public.clubs(api_external_id);
CREATE INDEX IF NOT EXISTS idx_players_club ON public.players(club_id);
CREATE INDEX IF NOT EXISTS idx_players_posicao_status ON public.players(posicao, status);
CREATE INDEX IF NOT EXISTS idx_players_api_ext ON public.players(api_external_id);
CREATE INDEX IF NOT EXISTS idx_rounds_competition_status ON public.rounds(competition_id, status);
CREATE INDEX IF NOT EXISTS idx_lineups_user_round ON public.lineups(user_id, round_id);
CREATE INDEX IF NOT EXISTS idx_stats_round_pontuacao ON public.player_round_stats(round_id, pontuacao_total DESC);
CREATE INDEX IF NOT EXISTS idx_leagues_competition ON public.leagues(competition_id);
CREATE INDEX IF NOT EXISTS idx_leagues_tipo ON public.leagues(tipo);
CREATE INDEX IF NOT EXISTS idx_leagues_codigo ON public.leagues(codigo_convite);
CREATE INDEX IF NOT EXISTS idx_sponsors_local_ativo ON public.sponsors(local_exibicao, ativo);

-- -----------------------------------------------------------------------------
-- 4. Row Level Security (RLS)
-- -----------------------------------------------------------------------------
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.competitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clubs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rounds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lineups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lineup_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.player_round_stats ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leagues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.league_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sponsors ENABLE ROW LEVEL SECURITY;

-- Catálogo esportivo e dados públicos (leitura aberta)
CREATE POLICY "competitions_public_read" ON public.competitions FOR SELECT USING (true);
CREATE POLICY "clubs_public_read" ON public.clubs FOR SELECT USING (true);
CREATE POLICY "players_public_read" ON public.players FOR SELECT USING (true);
CREATE POLICY "rounds_public_read" ON public.rounds FOR SELECT USING (true);
CREATE POLICY "stats_public_read" ON public.player_round_stats FOR SELECT USING (true);
CREATE POLICY "leagues_public_read" ON public.leagues FOR SELECT USING (true);
CREATE POLICY "sponsors_public_read" ON public.sponsors FOR SELECT USING (ativo = true);

-- Usuários: leitura pública para rankings; alteração apenas do próprio registro
CREATE POLICY "users_public_read" ON public.users FOR SELECT USING (true);
CREATE POLICY "users_self_insert" ON public.users FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "users_self_update" ON public.users FOR UPDATE USING (auth.uid() = id);

-- Ligas: usuários autenticados podem criar ligas privadas
CREATE POLICY "leagues_authenticated_create" ON public.leagues FOR INSERT
  WITH CHECK (auth.uid() IS NOT NULL AND tipo = 'privada');

-- Escalações: usuário edita apenas a própria escalação com rodada aberta
CREATE POLICY "lineups_read" ON public.lineups FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM public.rounds r
    WHERE r.id = lineups.round_id AND r.status <> 'aberta'
  )
);

CREATE POLICY "lineups_self_write" ON public.lineups FOR ALL
  USING (
    auth.uid() = user_id
    AND EXISTS (
      SELECT 1 FROM public.rounds r
      WHERE r.id = lineups.round_id AND r.status = 'aberta' AND r.data_fechamento > NOW()
    )
  )
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (
      SELECT 1 FROM public.rounds r
      WHERE r.id = lineups.round_id AND r.status = 'aberta' AND r.data_fechamento > NOW()
    )
  );

CREATE POLICY "lineup_players_read" ON public.lineup_players FOR SELECT USING (
  EXISTS (
    SELECT 1 FROM public.lineups l
    WHERE l.id = lineup_players.lineup_id
      AND (
        l.user_id = auth.uid()
        OR EXISTS (
          SELECT 1 FROM public.rounds r WHERE r.id = l.round_id AND r.status <> 'aberta'
        )
      )
  )
);

CREATE POLICY "lineup_players_self_write" ON public.lineup_players FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.lineups l
      JOIN public.rounds r ON r.id = l.round_id
      WHERE l.id = lineup_players.lineup_id
        AND l.user_id = auth.uid()
        AND r.status = 'aberta'
        AND r.data_fechamento > NOW()
    )
  );

CREATE POLICY "league_members_read" ON public.league_members FOR SELECT USING (true);
CREATE POLICY "league_members_self_join" ON public.league_members FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "league_members_self_leave" ON public.league_members FOR DELETE USING (auth.uid() = user_id);

-- Editores / Administradores podem gerenciar patrocinadores, status de atletas e rodadas
CREATE POLICY "sponsors_editor_manage" ON public.sponsors FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  );

CREATE POLICY "clubs_editor_manage" ON public.clubs FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  );

CREATE POLICY "players_editor_manage" ON public.players FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  );

CREATE POLICY "rounds_editor_update" ON public.rounds FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  );

CREATE POLICY "competitions_editor_manage" ON public.competitions FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.id = auth.uid() AND u.role IN ('editor', 'admin')
    )
  );

-- -----------------------------------------------------------------------------
-- 5. Habilitar Supabase Realtime para Parciais ao Vivo, Patrocinadores e Campeonatos
-- -----------------------------------------------------------------------------
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.player_round_stats;
  ALTER PUBLICATION supabase_realtime ADD TABLE public.rounds;
  ALTER PUBLICATION supabase_realtime ADD TABLE public.sponsors;
  ALTER PUBLICATION supabase_realtime ADD TABLE public.competitions;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;
