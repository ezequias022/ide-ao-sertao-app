-- =====================================================================
-- App de Registro de Conversões — Missão Ide ao Sertão
-- Migration 005: admin define senha provisória para uma pessoa
--
-- Para quem esqueceu a senha do site e não consegue entrar no app.
-- Regras:
--   * Só admin do app pode usar.
--   * Admin NÃO troca a senha de outro admin (só a própria).
--   * Senha de 6 a 72 caracteres, guardada criptografada (bcrypt), como o Supabase faz.
--   * Se o e-mail da pessoa ainda não tinha sido confirmado, fica confirmado
--     (o admin está garantindo quem é a pessoa), senão ela continuaria sem entrar.
--   * Cada troca fica registrada: quem trocou, de quem e quando. A senha NUNCA é registrada.
--
-- Para voltar ao estado anterior: supabase/desfazer/desfazer_005_admin_define_senha.sql
-- =====================================================================

begin;

create table public.app_senhas_redefinidas (
  id             uuid primary key default gen_random_uuid(),
  usuario_id     uuid not null references auth.users (id) on delete cascade,
  redefinida_por uuid not null references auth.users (id) on delete cascade,
  redefinida_em  timestamptz not null default now()
);

comment on table public.app_senhas_redefinidas is
  'Registro de senhas provisórias definidas por admins do app. Não guarda a senha.';

alter table public.app_senhas_redefinidas enable row level security;
revoke all on public.app_senhas_redefinidas from anon, public;
grant select on public.app_senhas_redefinidas to authenticated;

create policy "senhas redefinidas: admin ve" on public.app_senhas_redefinidas
  for select to authenticated using (public.app_is_admin());

create function public.app_definir_senha(p_usuario_id uuid, p_senha text)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not public.app_is_admin() then
    raise exception 'Acesso restrito aos admins do app';
  end if;

  if p_usuario_id is distinct from auth.uid()
     and exists (select 1 from public.app_papeis where user_id = p_usuario_id and papel = 'admin') then
    raise exception 'Não é possível trocar a senha de outro admin';
  end if;

  if p_senha is null or char_length(p_senha) < 6 or char_length(p_senha) > 72 then
    raise exception 'A senha precisa ter de 6 a 72 caracteres';
  end if;

  update auth.users
  set encrypted_password = extensions.crypt(p_senha, extensions.gen_salt('bf')),
      email_confirmed_at = coalesce(email_confirmed_at, now()),
      updated_at = now()
  where id = p_usuario_id;

  if not found then
    raise exception 'Conta não encontrada';
  end if;

  insert into public.app_senhas_redefinidas (usuario_id, redefinida_por)
  values (p_usuario_id, auth.uid());
end;
$$;

revoke execute on function public.app_definir_senha(uuid, text) from anon, public;
grant execute on function public.app_definir_senha(uuid, text) to authenticated;

commit;
