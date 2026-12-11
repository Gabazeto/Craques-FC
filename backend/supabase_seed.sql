-- =============================================================================
-- CraqueFC - Seed Inicial (Gauchão 2027 como campeonato de teste + Brasileirão)
-- Execute após o supabase_schema.sql
-- =============================================================================

INSERT INTO public.competitions (api_league_id, nome, temporada, ativo, em_teste) VALUES
  (477, 'Gauchão 2027', 2027, TRUE, TRUE),
  (71, 'Brasileirão Série A', 2026, TRUE, FALSE)
ON CONFLICT (api_league_id, temporada) DO NOTHING;

-- 12 Clubes Oficiais do Gauchão 2027
INSERT INTO public.clubs (competition_id, api_external_id, nome, sigla, logo_url, cor_primaria, cor_secundaria)
SELECT c.id, v.api_id, v.nome, v.sigla, v.logo, v.cor1, v.cor2
FROM public.competitions c
CROSS JOIN (
  VALUES
    (130, 'Grêmio', 'GRE', 'https://media.api-sports.io/football/teams/130.png', '#1D4ED8', '#FFFFFF'),
    (119, 'Internacional', 'INT', 'https://media.api-sports.io/football/teams/119.png', '#DC2626', '#FFFFFF'),
    (152, 'Juventude', 'JUV', 'https://media.api-sports.io/football/teams/152.png', '#16A34A', '#FFFFFF'),
    (7781, 'Caxias', 'CAX', 'https://media.api-sports.io/football/teams/7781.png', '#991B1B', '#1D4ED8'),
    (7775, 'Ypiranga', 'YPI', 'https://media.api-sports.io/football/teams/7775.png', '#CA8A04', '#16A34A'),
    (145, 'Brasil de Pelotas', 'BRA', 'https://media.api-sports.io/football/teams/145.png', '#DC2626', '#0F172A'),
    (15426, 'Guarany de Bagé', 'GUA', 'https://media.api-sports.io/football/teams/15426.png', '#B91C1C', '#FFFFFF'),
    (7801, 'Passo Fundo', 'PFU', 'https://media.api-sports.io/football/teams/7801.png', '#15803D', '#FFFFFF'),
    (20420, 'Monsoon', 'MON', 'https://media.api-sports.io/football/teams/20420.png', '#0284C7', '#FFFFFF'),
    (7778, 'São José', 'SJO', 'https://media.api-sports.io/football/teams/7778.png', '#1E40AF', '#FFFFFF'),
    (7784, 'Novo Hamburgo', 'NHA', 'https://media.api-sports.io/football/teams/7784.png', '#2563EB', '#FFFFFF'),
    (7787, 'São Luiz', 'SLU', 'https://media.api-sports.io/football/teams/7787.png', '#DC2626', '#FFFFFF')
) AS v(api_id, nome, sigla, logo, cor1, cor2)
WHERE c.api_league_id = 477 AND c.temporada = 2027
ON CONFLICT (sigla) DO NOTHING;

INSERT INTO public.rounds (competition_id, numero, status, data_fechamento)
SELECT id, 1, 'aberta', NOW() + INTERVAL '2 days 14 hours'
FROM public.competitions WHERE api_league_id = 477 AND temporada = 2027
ON CONFLICT (competition_id, numero) DO NOTHING;

INSERT INTO public.leagues (competition_id, nome, tipo, patrocinador_nome, patrocinador_banner_url, premiacao_texto, codigo_convite)
SELECT c.id, 'Copa Gauchão BetMaster 2027', 'patrocinada', 'BetMaster Pro', 'https://cdn.craquefc.app/banners/betmaster-master.png', 'R$ 50.000 em prêmios + Camisa Oficial', 'GAUCHAO27'
FROM public.competitions c WHERE c.api_league_id = 477 AND c.temporada = 2027
ON CONFLICT (codigo_convite) DO NOTHING;

INSERT INTO public.sponsors (nome, banner_url, link_destino, local_exibicao, ativo) VALUES
  ('Patrocinador Master • Gauchão 2027', 'https://cdn.craquefc.app/sponsors/campo-topo.png', 'https://craquefc.app/p/master', 'campo_topo', TRUE),
  ('Arena Prime Bank • Conta Oficial', 'https://cdn.craquefc.app/sponsors/campo-base.png', 'https://craquefc.app/p/arenaprime', 'campo_base', TRUE),
  ('TurboBolt Energy', 'https://cdn.craquefc.app/sponsors/boost.png', 'https://craquefc.app/p/turbobolt', 'boost', TRUE),
  ('BetMaster Pro', 'https://cdn.craquefc.app/sponsors/liga.png', 'https://craquefc.app/p/betmaster', 'liga', TRUE);

-- Exemplos de jogadores do Gauchão 2027 com fotos reais da API-Football
INSERT INTO public.players (api_external_id, nome, posicao, club_id, photo_url, preco, media_pontos, ultima_pontuacao, em_alta, status)
SELECT 2939, 'Martin Braithwaite', 'ATA', id, 'https://media.api-sports.io/football/players/2939.png', 16.50, 9.20, 14.50, TRUE, 'provavel'
FROM public.clubs WHERE sigla = 'GRE'
ON CONFLICT (api_external_id) DO NOTHING;

INSERT INTO public.players (api_external_id, nome, posicao, club_id, photo_url, preco, media_pontos, ultima_pontuacao, em_alta, status)
SELECT 10188, 'Alan Patrick', 'MEI', id, 'https://media.api-sports.io/football/players/10188.png', 16.90, 9.45, 16.00, TRUE, 'provavel'
FROM public.clubs WHERE sigla = 'INT'
ON CONFLICT (api_external_id) DO NOTHING;

INSERT INTO public.players (api_external_id, nome, posicao, club_id, photo_url, preco, media_pontos, ultima_pontuacao, em_alta, status)
SELECT 10540, 'Sergio Rochet', 'GOL', id, 'https://media.api-sports.io/football/players/10540.png', 11.40, 6.80, 11.00, TRUE, 'provavel'
FROM public.clubs WHERE sigla = 'INT'
ON CONFLICT (api_external_id) DO NOTHING;

INSERT INTO public.players (api_external_id, nome, posicao, club_id, photo_url, preco, media_pontos, ultima_pontuacao, em_alta, status)
SELECT 10048, 'Nenê', 'MEI', id, 'https://media.api-sports.io/football/players/10048.png', 11.20, 6.90, 9.50, FALSE, 'provavel'
FROM public.clubs WHERE sigla = 'JUV'
ON CONFLICT (api_external_id) DO NOTHING;
