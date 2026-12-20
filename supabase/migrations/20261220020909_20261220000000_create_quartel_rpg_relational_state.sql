/*
# Quartel RPG: estado relacional e economia dupla

1. Objetivo
- Cria o armazenamento relacional do Quartel sem apagar ou substituir a tabela legada `app_state`.
- Mantém o aplicativo single-tenant, sem tela de login: o perfil estável é `default`.
- Importa uma única vez os dados existentes em `app_state`, quando houver, para que missões, Vitrine, finanças e histórico continuem disponíveis.

2. Novas tabelas
- `profiles`: saldo real, PA, nível, XP, GP, HP, classe e atributos ATQ/DEF/INT/SOR.
- `missions`: uma linha por missão, com categoria, coluna do quadro, duração e recompensa de PA.
- `mission_steps`: micropassos normalizados, ligados a uma missão.
- `inventory`: recompensas da Vitrine e itens do Armeiro, com custos, raridade, bônus e data limite.
- `equipped_items`: item equipado por perfil e slot.
- `combat_state`: cronômetro persistente, sorteio do dia, sequência e Boss semanal.
- `economy_log`: registros financeiros, sessões de foco, ganhos de GP/XP/PA e eventos de combate.
- `financial_accounts`: contas recorrentes do Cofre Real.
- `financial_goals`: metas financeiras do Cofre Real.

3. Migração de dados
- O estado legado é lido de `app_state` somente para preencher linhas que ainda não existem.
- A tabela `app_state` não é removida para preservar backups e compatibilidade.
- IDs existentes em JSON são mantidos quando presentes; nenhuma missão ou item é duplicado em reexecuções.

4. Segurança
- Todas as tabelas novas têm RLS habilitado.
- Como o app não possui autenticação, as políticas `anon, authenticated` permitem acesso ao único perfil compartilhado `default`.
- Grants explícitos cobrem somente as operações usadas pelo app.

5. Notas importantes
- O navegador deverá hidratar o perfil relacional antes de qualquer gravação.
- A coluna `is_hydrated` não é persistida: é uma trava de sessão no cliente para impedir sobrescrita antes do primeiro fetch.
- Campos JSON restantes em `inventory.metadata` e `economy_log.metadata` são apenas metadados de eventos, não o estado principal do aplicativo.
*/

CREATE TABLE IF NOT EXISTS profiles (
  profile_id text PRIMARY KEY DEFAULT 'default',
  money numeric(12,2) NOT NULL DEFAULT 0,
  pa integer NOT NULL DEFAULT 0,
  level integer NOT NULL DEFAULT 1,
  xp integer NOT NULL DEFAULT 0,
  gp integer NOT NULL DEFAULT 0,
  hp_current integer NOT NULL DEFAULT 100,
  hp_max integer NOT NULL DEFAULT 100,
  class_name text NOT NULL DEFAULT 'Iniciado',
  atk integer NOT NULL DEFAULT 1,
  def integer NOT NULL DEFAULT 1,
  int_stat integer NOT NULL DEFAULT 1,
  luck integer NOT NULL DEFAULT 1,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS missions (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  profile_id text NOT NULL DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  title text NOT NULL,
  zone text NOT NULL DEFAULT 'Geral',
  col smallint NOT NULL DEFAULT 0 CHECK (col IN (0,1)),
  focus integer NOT NULL DEFAULT 0,
  sort_order integer NOT NULL DEFAULT 0,
  default_mins integer CHECK (default_mins IS NULL OR default_mins > 0),
  reward_pa integer CHECK (reward_pa IS NULL OR reward_pa >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  done_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS mission_steps (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  mission_id text NOT NULL REFERENCES missions(id) ON DELETE CASCADE,
  text_value text NOT NULL,
  is_done boolean NOT NULL DEFAULT false,
  sort_order integer NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS inventory (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  profile_id text NOT NULL DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  name text NOT NULL,
  item_type text NOT NULL DEFAULT 'reward',
  slot text,
  rarity text NOT NULL DEFAULT 'Comum',
  cost_gp integer NOT NULL DEFAULT 0 CHECK (cost_gp >= 0),
  cost_money numeric(12,2) NOT NULL DEFAULT 0,
  cost_pa integer NOT NULL DEFAULT 0 CHECK (cost_pa >= 0),
  bonuses jsonb NOT NULL DEFAULT '{}'::jsonb,
  due_date date,
  won_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb
);

CREATE TABLE IF NOT EXISTS equipped_items (
  profile_id text NOT NULL DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  slot text NOT NULL,
  item_id text NOT NULL REFERENCES inventory(id) ON DELETE CASCADE,
  equipped_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (profile_id, slot)
);

CREATE TABLE IF NOT EXISTS combat_state (
  profile_id text PRIMARY KEY DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  boss_name text NOT NULL DEFAULT 'Espectro do Ruído',
  boss_key text NOT NULL DEFAULT 'weekly-noise',
  boss_max_hp integer NOT NULL DEFAULT 1000,
  boss_hp integer NOT NULL DEFAULT 1000,
  boss_week_key date NOT NULL DEFAULT CURRENT_DATE,
  last_rollover date,
  timer_ends_at timestamptz,
  timer_mins integer,
  timer_pa integer,
  timer_mode text NOT NULL DEFAULT 'foco',
  target_mission_id text REFERENCES missions(id) ON DELETE SET NULL,
  active_sub_id text,
  sessions integer NOT NULL DEFAULT 0,
  streak integer NOT NULL DEFAULT 0,
  best integer NOT NULL DEFAULT 0,
  draw_date date,
  draw_mission_id text REFERENCES missions(id) ON DELETE SET NULL,
  draw_mins integer,
  draw_pa integer,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS economy_log (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  profile_id text NOT NULL DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  kind text NOT NULL,
  label text,
  amount numeric(12,2) NOT NULL DEFAULT 0,
  pa_delta integer NOT NULL DEFAULT 0,
  gp_delta integer NOT NULL DEFAULT 0,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  occurred_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS financial_accounts (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  profile_id text NOT NULL DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  name text NOT NULL,
  value numeric(12,2) NOT NULL DEFAULT 0,
  due_date date,
  last_paid text,
  rem_at timestamptz,
  rem_confirmed boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS financial_goals (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  profile_id text NOT NULL DEFAULT 'default' REFERENCES profiles(profile_id) ON DELETE CASCADE,
  name text NOT NULL,
  target numeric(12,2) NOT NULL DEFAULT 0,
  loot_id text REFERENCES inventory(id) ON DELETE SET NULL,
  sort_order integer NOT NULL DEFAULT 0,
  done_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS missions_profile_order_idx ON missions(profile_id, col, sort_order);
CREATE INDEX IF NOT EXISTS mission_steps_mission_order_idx ON mission_steps(mission_id, sort_order);
CREATE INDEX IF NOT EXISTS inventory_profile_type_idx ON inventory(profile_id, item_type, won_at);
CREATE INDEX IF NOT EXISTS economy_log_profile_time_idx ON economy_log(profile_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS financial_accounts_profile_idx ON financial_accounts(profile_id);
CREATE INDEX IF NOT EXISTS financial_goals_profile_idx ON financial_goals(profile_id, sort_order);

INSERT INTO profiles (profile_id, money, pa, level, xp, gp, hp_current, hp_max, class_name, atk, def, int_stat, luck)
SELECT
  'default',
  COALESCE(NULLIF(data->>'money','')::numeric, 0),
  COALESCE(NULLIF(data->>'pa','')::integer, 0),
  1, 0, 0, 100, 100, 'Iniciado', 1, 1, 1, 1
FROM app_state
WHERE profile_id = 'default'
UNION ALL
SELECT 'default', 0, 0, 1, 0, 0, 100, 100, 'Iniciado', 1, 1, 1, 1
WHERE NOT EXISTS (SELECT 1 FROM app_state WHERE profile_id = 'default')
ON CONFLICT (profile_id) DO NOTHING;

INSERT INTO missions (id, profile_id, title, zone, col, focus, sort_order, default_mins, reward_pa, created_at, done_at)
SELECT
  m->>'id', 'default', COALESCE(m->>'title','Missão'), COALESCE(NULLIF(m->>'zone',''),'Geral'),
  LEAST(1, GREATEST(0, COALESCE(NULLIF(m->>'col','')::integer, 0))),
  COALESCE(NULLIF(m->>'focus','')::integer, 0), COALESCE(NULLIF(m->>'order','')::integer, 0),
  NULLIF(m->>'mins','')::integer, NULLIF(m->>'pa','')::integer,
  COALESCE(to_timestamp(NULLIF(m->>'createdAt','')::numeric / 1000), now()),
  CASE WHEN NULLIF(m->>'doneAt','') IS NULL THEN NULL ELSE to_timestamp((m->>'doneAt')::numeric / 1000) END
FROM app_state a, jsonb_array_elements(COALESCE(a.data->'missions','[]'::jsonb)) m
WHERE a.profile_id = 'default' AND NULLIF(m->>'id','') IS NOT NULL
ON CONFLICT (id) DO NOTHING;

INSERT INTO mission_steps (id, mission_id, text_value, is_done, sort_order)
SELECT
  COALESCE(s->>'id', gen_random_uuid()::text), m->>'id', COALESCE(s->>'text',''), COALESCE((s->>'done')::boolean, false), row_number() OVER (PARTITION BY m->>'id' ORDER BY ordinality) - 1
FROM app_state a
CROSS JOIN LATERAL jsonb_array_elements(COALESCE(a.data->'missions','[]'::jsonb)) m
CROSS JOIN LATERAL jsonb_array_elements(COALESCE(m->'subs','[]'::jsonb)) WITH ORDINALITY s(s, ordinality)
WHERE a.profile_id = 'default' AND NULLIF(m->>'id','') IS NOT NULL AND COALESCE(s->>'text','') <> ''
ON CONFLICT (id) DO NOTHING;

INSERT INTO inventory (id, profile_id, name, item_type, rarity, cost_money, cost_pa, due_date, won_at, created_at, metadata)
SELECT
  l->>'id', 'default', COALESCE(l->>'name','Recompensa'), 'reward', 'Comum',
  COALESCE(NULLIF(l->>'money','')::numeric, 0), COALESCE(NULLIF(l->>'pa','')::integer, 0),
  NULLIF(l->>'dueDate','')::date,
  CASE WHEN NULLIF(l->>'wonAt','') IS NULL THEN NULL ELSE to_timestamp((l->>'wonAt')::numeric / 1000) END,
  COALESCE(to_timestamp(NULLIF(l->>'createdAt','')::numeric / 1000), now()),
  jsonb_build_object('lembreteVesperaVisto', COALESCE((l->>'lembreteVesperaVisto')::boolean, false), 'lembreteDiaVisto', COALESCE((l->>'lembreteDiaVisto')::boolean, false), 'order', COALESCE(NULLIF(l->>'order','')::integer, 0))
FROM app_state a, jsonb_array_elements(COALESCE(a.data->'loot','[]'::jsonb)) l
WHERE a.profile_id = 'default' AND NULLIF(l->>'id','') IS NOT NULL
ON CONFLICT (id) DO NOTHING;

INSERT INTO financial_accounts (id, profile_id, name, value, due_date, last_paid, rem_at, rem_confirmed)
SELECT
  b->>'id', 'default', COALESCE(b->>'name','Conta'), COALESCE(NULLIF(b->>'value','')::numeric, 0), NULLIF(b->>'dueDate','')::date, NULLIF(b->>'lastPaid',''),
  CASE WHEN NULLIF(b->>'remAt','') IS NULL THEN NULL ELSE to_timestamp((b->>'remAt')::numeric / 1000) END,
  COALESCE((b->>'remConfirmed')::boolean, false)
FROM app_state a, jsonb_array_elements(COALESCE(a.data->'bills','[]'::jsonb)) b
WHERE a.profile_id = 'default' AND NULLIF(b->>'id','') IS NOT NULL
ON CONFLICT (id) DO NOTHING;

INSERT INTO financial_goals (id, profile_id, name, target, loot_id, sort_order, done_at, created_at)
SELECT
  g->>'id', 'default', COALESCE(g->>'name','Meta'), COALESCE(NULLIF(g->>'target','')::numeric, 0), NULLIF(g->>'lootId',''), COALESCE(NULLIF(g->>'order','')::integer, 0),
  CASE WHEN NULLIF(g->>'doneAt','') IS NULL THEN NULL ELSE to_timestamp((g->>'doneAt')::numeric / 1000) END,
  COALESCE(to_timestamp(NULLIF(g->>'createdAt','')::numeric / 1000), now())
FROM app_state a, jsonb_array_elements(COALESCE(a.data->'goals','[]'::jsonb)) g
WHERE a.profile_id = 'default' AND NULLIF(g->>'id','') IS NOT NULL
ON CONFLICT (id) DO NOTHING;

INSERT INTO economy_log (id, profile_id, kind, label, amount, pa_delta, metadata, occurred_at)
SELECT
  h->>'id', 'default', 'focus_session', NULLIF(h->>'mission',''), 0, COALESCE(NULLIF(h->>'pa','')::integer, 0), h - 'id', COALESCE(to_timestamp(NULLIF(h->>'at','')::numeric / 1000), now())
FROM app_state a, jsonb_array_elements(COALESCE(a.data->'history','[]'::jsonb)) h
WHERE a.profile_id = 'default' AND NULLIF(h->>'id','') IS NOT NULL
ON CONFLICT (id) DO NOTHING;

INSERT INTO economy_log (id, profile_id, kind, label, amount, metadata, occurred_at)
SELECT
  ml->>'id', 'default', COALESCE(NULLIF(ml->>'type',''),'manual'), NULLIF(ml->>'label',''), COALESCE(NULLIF(ml->>'amount','')::numeric, 0), ml - 'id', COALESCE(to_timestamp(NULLIF(ml->>'at','')::numeric / 1000), now())
FROM app_state a, jsonb_array_elements(COALESCE(a.data->'moneyLog','[]'::jsonb)) ml
WHERE a.profile_id = 'default' AND NULLIF(ml->>'id','') IS NOT NULL
ON CONFLICT (id) DO NOTHING;

INSERT INTO combat_state (profile_id, timer_ends_at, timer_mins, timer_pa, timer_mode, target_mission_id, active_sub_id, sessions, streak, best, draw_date, draw_mission_id, draw_mins, draw_pa)
SELECT
  'default',
  CASE WHEN NULLIF(data->'timer'->>'endsAt','') IS NULL THEN NULL ELSE to_timestamp((data->'timer'->>'endsAt')::numeric / 1000) END,
  NULLIF(data->'timer'->>'mins','')::integer,
  NULLIF(data->'timer'->>'pa','')::integer,
  COALESCE(NULLIF(data->'timer'->>'mode',''),'foco'),
  NULLIF(data->'timer'->>'targetId',''), NULLIF(data->'timer'->>'activeSubId',''),
  COALESCE(NULLIF(data->'timer'->>'sessions','')::integer, 0), COALESCE(NULLIF(data->'timer'->>'streak','')::integer, 0), COALESCE(NULLIF(data->'timer'->>'best','')::integer, 0),
  NULLIF(data->'draw'->>'date','')::date, NULLIF(data->'draw'->>'missionId',''), NULLIF(data->'draw'->>'mins','')::integer, NULLIF(data->'draw'->>'pa','')::integer
FROM app_state
WHERE profile_id = 'default'
ON CONFLICT (profile_id) DO NOTHING;

INSERT INTO combat_state (profile_id)
SELECT 'default' WHERE NOT EXISTS (SELECT 1 FROM combat_state WHERE profile_id = 'default')
ON CONFLICT (profile_id) DO NOTHING;

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE missions ENABLE ROW LEVEL SECURITY;
ALTER TABLE mission_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE equipped_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE combat_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE economy_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE financial_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE financial_goals ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE, DELETE ON profiles, missions, mission_steps, inventory, equipped_items, combat_state, economy_log, financial_accounts, financial_goals TO anon, authenticated;

DROP POLICY IF EXISTS "anon_select_profiles" ON profiles;
CREATE POLICY "anon_select_profiles" ON profiles FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_profiles" ON profiles;
CREATE POLICY "anon_insert_profiles" ON profiles FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_profiles" ON profiles;
CREATE POLICY "anon_update_profiles" ON profiles FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_profiles" ON profiles;
CREATE POLICY "anon_delete_profiles" ON profiles FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_missions" ON missions;
CREATE POLICY "anon_select_missions" ON missions FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_missions" ON missions;
CREATE POLICY "anon_insert_missions" ON missions FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_missions" ON missions;
CREATE POLICY "anon_update_missions" ON missions FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_missions" ON missions;
CREATE POLICY "anon_delete_missions" ON missions FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_mission_steps" ON mission_steps;
CREATE POLICY "anon_select_mission_steps" ON mission_steps FOR SELECT TO anon, authenticated USING (EXISTS (SELECT 1 FROM missions WHERE missions.id = mission_steps.mission_id AND missions.profile_id = 'default'));
DROP POLICY IF EXISTS "anon_insert_mission_steps" ON mission_steps;
CREATE POLICY "anon_insert_mission_steps" ON mission_steps FOR INSERT TO anon, authenticated WITH CHECK (EXISTS (SELECT 1 FROM missions WHERE missions.id = mission_steps.mission_id AND missions.profile_id = 'default'));
DROP POLICY IF EXISTS "anon_update_mission_steps" ON mission_steps;
CREATE POLICY "anon_update_mission_steps" ON mission_steps FOR UPDATE TO anon, authenticated USING (EXISTS (SELECT 1 FROM missions WHERE missions.id = mission_steps.mission_id AND missions.profile_id = 'default')) WITH CHECK (EXISTS (SELECT 1 FROM missions WHERE missions.id = mission_steps.mission_id AND missions.profile_id = 'default'));
DROP POLICY IF EXISTS "anon_delete_mission_steps" ON mission_steps;
CREATE POLICY "anon_delete_mission_steps" ON mission_steps FOR DELETE TO anon, authenticated USING (EXISTS (SELECT 1 FROM missions WHERE missions.id = mission_steps.mission_id AND missions.profile_id = 'default'));

DROP POLICY IF EXISTS "anon_select_inventory" ON inventory;
CREATE POLICY "anon_select_inventory" ON inventory FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_inventory" ON inventory;
CREATE POLICY "anon_insert_inventory" ON inventory FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_inventory" ON inventory;
CREATE POLICY "anon_update_inventory" ON inventory FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_inventory" ON inventory;
CREATE POLICY "anon_delete_inventory" ON inventory FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_equipped_items" ON equipped_items;
CREATE POLICY "anon_select_equipped_items" ON equipped_items FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_equipped_items" ON equipped_items;
CREATE POLICY "anon_insert_equipped_items" ON equipped_items FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_equipped_items" ON equipped_items;
CREATE POLICY "anon_update_equipped_items" ON equipped_items FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_equipped_items" ON equipped_items;
CREATE POLICY "anon_delete_equipped_items" ON equipped_items FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_combat_state" ON combat_state;
CREATE POLICY "anon_select_combat_state" ON combat_state FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_combat_state" ON combat_state;
CREATE POLICY "anon_insert_combat_state" ON combat_state FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_combat_state" ON combat_state;
CREATE POLICY "anon_update_combat_state" ON combat_state FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_combat_state" ON combat_state;
CREATE POLICY "anon_delete_combat_state" ON combat_state FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_economy_log" ON economy_log;
CREATE POLICY "anon_select_economy_log" ON economy_log FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_economy_log" ON economy_log;
CREATE POLICY "anon_insert_economy_log" ON economy_log FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_economy_log" ON economy_log;
CREATE POLICY "anon_update_economy_log" ON economy_log FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_economy_log" ON economy_log;
CREATE POLICY "anon_delete_economy_log" ON economy_log FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_financial_accounts" ON financial_accounts;
CREATE POLICY "anon_select_financial_accounts" ON financial_accounts FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_financial_accounts" ON financial_accounts;
CREATE POLICY "anon_insert_financial_accounts" ON financial_accounts FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_financial_accounts" ON financial_accounts;
CREATE POLICY "anon_update_financial_accounts" ON financial_accounts FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_financial_accounts" ON financial_accounts;
CREATE POLICY "anon_delete_financial_accounts" ON financial_accounts FOR DELETE TO anon, authenticated USING (profile_id = 'default');

DROP POLICY IF EXISTS "anon_select_financial_goals" ON financial_goals;
CREATE POLICY "anon_select_financial_goals" ON financial_goals FOR SELECT TO anon, authenticated USING (profile_id = 'default');
DROP POLICY IF EXISTS "anon_insert_financial_goals" ON financial_goals;
CREATE POLICY "anon_insert_financial_goals" ON financial_goals FOR INSERT TO anon, authenticated WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_update_financial_goals" ON financial_goals;
CREATE POLICY "anon_update_financial_goals" ON financial_goals FOR UPDATE TO anon, authenticated USING (profile_id = 'default') WITH CHECK (profile_id = 'default');
DROP POLICY IF EXISTS "anon_delete_financial_goals" ON financial_goals;
CREATE POLICY "anon_delete_financial_goals" ON financial_goals FOR DELETE TO anon, authenticated USING (profile_id = 'default');