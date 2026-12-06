-- =====================================================================
-- Testes da migration 005: admin define senha provisória.
-- Roda depois de 10..40, aproveitando as contas criadas.
-- No fim, testa também o script de desfazer.
-- =====================================================================
\set ON_ERROR_STOP on
\set QUIET on

\set admin    '''a0000000-0000-0000-0000-000000000001'''
\set admin2   '''a0000000-0000-0000-0000-000000000002'''
\set lider1   '''b0000000-0000-0000-0000-000000000001'''
\set lider2   '''b0000000-0000-0000-0000-000000000002'''
\set semfunc  '''c0000000-0000-0000-0000-000000000001'''

-- Segundo admin
insert into auth.users (id, email) values (:admin2, 'admin2@teste');
insert into public.perfis (id, nome, email) values (:admin2, 'Admin Dois', 'admin2@teste');
insert into public.app_papeis (user_id, papel) values (:admin2, 'admin');

-- Situação de antes: senha antiga e e-mail não confirmado
update auth.users set encrypted_password = extensions.crypt('antiga1', extensions.gen_salt('bf')), email_confirmed_at = null
where id = :semfunc;

-- ---------------------------------------------------------------------
-- Quem não é admin não troca senha
-- ---------------------------------------------------------------------
select tests.como(:lider1);
set role authenticated;
select tests.bloqueado(format($$select public.app_definir_senha(%L, 'nova123')$$, :semfunc), 'líder não define senha de ninguém');
select tests.bloqueado(format($$select public.app_definir_senha(%L, 'nova123')$$, :lider1), 'líder não usa a função nem para si mesmo');
select tests.bloqueado($$update auth.users set encrypted_password = 'x'$$, 'ninguém mexe direto na tabela de contas');
reset role;

select set_config('request.jwt.claims', '', false);
set role anon;
select tests.bloqueado(format($$select public.app_definir_senha(%L, 'nova123')$$, :semfunc), 'anônimo não define senha');
reset role;

-- ---------------------------------------------------------------------
-- Admin
-- ---------------------------------------------------------------------
select tests.como(:admin);
set role authenticated;

select public.app_definir_senha(:semfunc, 'Ide2026');
reset role;

select tests.ok(
  (select encrypted_password = extensions.crypt('Ide2026', encrypted_password) from auth.users where id = :semfunc),
  'admin define a senha provisória (bcrypt confere)');
select tests.ok(
  (select encrypted_password <> extensions.crypt('antiga1', encrypted_password) from auth.users where id = :semfunc),
  'a senha antiga deixa de valer');
select tests.ok(
  (select encrypted_password not like '%Ide2026%' from auth.users where id = :semfunc),
  'a senha fica criptografada, nunca em texto');
select tests.ok(
  (select email_confirmed_at is not null from auth.users where id = :semfunc),
  'e-mail pendente fica confirmado');

select tests.como(:admin);
set role authenticated;
select tests.bloqueado(format($$select public.app_definir_senha(%L, 'nova123')$$, :admin2), 'admin não troca a senha de outro admin');
select tests.bloqueado(format($$select public.app_definir_senha(%L, '12345')$$, :lider2), 'senha com menos de 6 caracteres é recusada');
select tests.bloqueado(format($$select public.app_definir_senha(%L, %L)$$, :lider2, repeat('x', 73)), 'senha com mais de 72 caracteres é recusada');
select tests.bloqueado($$select public.app_definir_senha(gen_random_uuid(), 'nova123')$$, 'conta inexistente é avisada');
select public.app_definir_senha(:admin, 'minhaNova1');
select tests.ok(true, 'admin pode trocar a própria senha');

select tests.ok((select count(*) from public.app_senhas_redefinidas) = 2, 'admin vê o registro das trocas');
select tests.ok(
  (select redefinida_por = :admin::uuid from public.app_senhas_redefinidas where usuario_id = :semfunc),
  'registro mostra quem trocou');
reset role;

select tests.ok(
  not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'app_senhas_redefinidas' and column_name ilike '%senha%' and column_name <> 'senhas'
      and column_name not in ('usuario_id', 'redefinida_por', 'redefinida_em', 'id')
  ),
  'registro não tem coluna de senha');

select tests.como(:lider1);
set role authenticated;
select tests.ok((select count(*) from public.app_senhas_redefinidas) = 0, 'líder não vê o registro das trocas');
reset role;

-- ---------------------------------------------------------------------
-- Desfazer a 005
-- ---------------------------------------------------------------------
\i __DESFAZER__/desfazer_005_admin_define_senha.sql

select tests.ok(
  not exists (select 1 from pg_proc where proname = 'app_definir_senha'),
  'após desfazer: função removida');
select tests.ok(
  (select encrypted_password = extensions.crypt('Ide2026', encrypted_password) from auth.users where id = :semfunc),
  'após desfazer: a senha definida continua valendo');

\echo ''
\echo 'Testes da senha provisória passaram.'
