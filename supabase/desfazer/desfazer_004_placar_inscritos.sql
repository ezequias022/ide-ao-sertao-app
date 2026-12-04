-- =====================================================================
-- DESFAZER a migration 004: volta o placar a ser só de admins e líderes
-- (estado da versão 0.4.1). Não apaga nenhum dado.
-- =====================================================================

begin;

drop policy if exists "placar: inscrito no evento ouve" on realtime.messages;

-- Placar de volta à regra anterior (admin ou líder do evento).
create or replace function public.app_placar(p_evento_id uuid)
returns table (grupo_id uuid, grupo_nome text, total bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select g.id, g.nome, count(c.id)
  from public.app_grupos g
  left join public.app_conversoes c on c.grupo_id = g.id
  where g.evento_id = p_evento_id
    and (public.app_is_admin() or public.app_lidera_evento(p_evento_id))
  group by g.id, g.nome
  order by count(c.id) desc, g.nome;
$$;

drop function if exists public.app_eventos_inscrito();
drop function if exists public.app_inscrito_no_evento(uuid);

commit;
