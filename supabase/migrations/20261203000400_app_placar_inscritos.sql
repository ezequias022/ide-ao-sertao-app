-- =====================================================================
-- App de Registro de Conversões — Missão Ide ao Sertão
-- Migration 004: inscritos no evento também veem o placar
--
-- Quem tem inscrição no evento pelo site (status 'pendente' ou
-- 'aprovado'; 'rejeitado' fica de fora) passa a ver o placar completo
-- daquele evento, igual aos líderes. O placar só tem números: nenhum
-- dado pessoal é liberado. Inscritos NÃO registram conversões.
--
-- Do site, só LÊ public.inscricoes. Nada do site é alterado.
-- Para voltar ao estado anterior: supabase/desfazer/desfazer_004_placar_inscritos.sql
-- =====================================================================

begin;

-- O usuário logado está inscrito (pendente ou aprovado) no evento do site
-- ligado a este impacto? Comparação em texto para funcionar com uuid ou número.
create function public.app_inscrito_no_evento(p_evento_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.app_eventos e
    join public.inscricoes i on i.evento_id::text = e.evento_site_id::text
    where e.id = p_evento_id
      and i.usuario_id::text = auth.uid()::text
      and i.status in ('pendente', 'aprovado')
  );
$$;

-- Placar: agora também para inscritos. Continua só com contagens.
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
    and (
      public.app_is_admin()
      or public.app_lidera_evento(p_evento_id)
      or public.app_inscrito_no_evento(p_evento_id)
    )
  group by g.id, g.nome
  order by count(c.id) desc, g.nome;
$$;

-- Eventos do app em que o usuário logado está inscrito pelo site,
-- já ativos ou encerrados (planejado ainda não tem placar para mostrar).
create function public.app_eventos_inscrito()
returns table (
  evento_id   uuid,
  status      text,
  nome        text,
  local       text,
  data_inicio date,
  data_fim    date
)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct e.id, e.status, s.nome::text, s.local::text, s.data_inicio::date, s.data_fim::date
  from public.app_eventos e
  join public.eventos s on s.id = e.evento_site_id
  join public.inscricoes i on i.evento_id::text = e.evento_site_id::text
  where i.usuario_id::text = auth.uid()::text
    and i.status in ('pendente', 'aprovado')
    and e.status in ('ativo', 'encerrado')
  order by s.data_inicio::date desc;
$$;

revoke execute on function public.app_inscrito_no_evento(uuid), public.app_eventos_inscrito() from anon, public;
grant execute on function public.app_inscrito_no_evento(uuid), public.app_eventos_inscrito() to authenticated;

-- Tempo real: inscritos também ouvem o canal do placar do evento.
-- (Regras de acesso somam: as de admin e líder continuam valendo.)
create policy "placar: inscrito no evento ouve"
on realtime.messages
for select
to authenticated
using (
  realtime.topic() like 'placar:%'
  and public.app_inscrito_no_evento(nullif(split_part(realtime.topic(), ':', 2), '')::uuid)
);

commit;
