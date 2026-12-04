-- =====================================================================
-- Testes da migration 004: inscritos no evento veem o placar.
-- Roda depois de 10, 20 e 30, aproveitando os dados.
-- No fim, testa também o script de desfazer.
-- =====================================================================
\set ON_ERROR_STOP on
\set QUIET on

\set pendente  '''e1000000-0000-0000-0000-000000000001'''
\set aprovado  '''e1000000-0000-0000-0000-000000000002'''
\set rejeitado '''e1000000-0000-0000-0000-000000000003'''
\set semfunc   '''c0000000-0000-0000-0000-000000000001'''

select ev, ev_antigo, g2 from tests.ids \gset

insert into auth.users (id, email) values
  (:pendente, 'pendente@teste'), (:aprovado, 'aprovado@teste'), (:rejeitado, 'rejeitado@teste');
insert into public.perfis (id, nome, email) values
  (:pendente, 'Inscrito Pendente', 'pendente@teste'),
  (:aprovado, 'Inscrito Aprovado', 'aprovado@teste'),
  (:rejeitado, 'Inscrito Rejeitado', 'rejeitado@teste');
insert into public.inscricoes (usuario_id, evento_id, status) values
  (:pendente, __ID1__, 'pendente'),
  (:aprovado, __ID1__, 'aprovado'),
  (:rejeitado, __ID1__, 'rejeitado');

-- Uma conversão no evento para o placar ter número
insert into public.app_conversoes (id, evento_id, grupo_id, registrado_por, nome, endereco, consentimento, registrado_em)
values ('d0000000-0000-0000-0000-000000000099', :'ev', :'g2', 'b0000000-0000-0000-0000-000000000002',
        'Pessoa Placar', 'Rua Q', true, now());

-- ---------------------------------------------------------------------
-- Inscrito pendente
-- ---------------------------------------------------------------------
select tests.como(:pendente);
set role authenticated;
select tests.ok((select count(*) from public.app_eventos_inscrito()) = 1, 'inscrito pendente vê o evento ativo');
select tests.ok(
  (select total from public.app_placar(:'ev') where grupo_id = :'g2') = 1,
  'inscrito pendente vê o placar do evento');
select tests.ok((select count(*) from public.app_placar(:'ev_antigo')) = 0, 'inscrito não vê placar de evento em que não está inscrito');
select tests.ok((select count(*) from public.app_conversoes) = 0, 'inscrito não vê nenhum dado pessoal');
select tests.ok((select count(*) from public.app_meus_eventos()) = 0, 'inscrito não aparece como líder');
select tests.bloqueado(
  format($$insert into public.app_conversoes (id, evento_id, grupo_id, nome, endereco, consentimento, registrado_em)
           values (gen_random_uuid(), %L, %L, 'Fulano', 'Rua X', true, now())$$, :'ev', :'g2'),
  'inscrito não registra conversão');
reset role;

-- ---------------------------------------------------------------------
-- Inscrito aprovado
-- ---------------------------------------------------------------------
select tests.como(:aprovado);
set role authenticated;
select tests.ok((select count(*) from public.app_placar(:'ev')) > 0, 'inscrito aprovado vê o placar');
reset role;

-- Evento planejado não aparece para o inscrito
update public.app_eventos set status = 'planejado' where id = :'ev';
select tests.como(:aprovado);
set role authenticated;
select tests.ok((select count(*) from public.app_eventos_inscrito()) = 0, 'evento planejado não aparece para inscrito');
reset role;
update public.app_eventos set status = 'ativo' where id = :'ev';

-- ---------------------------------------------------------------------
-- Rejeitado e conta sem inscrição
-- ---------------------------------------------------------------------
select tests.como(:rejeitado);
set role authenticated;
select tests.ok((select count(*) from public.app_eventos_inscrito()) = 0, 'inscrição rejeitada não vê o evento');
select tests.ok((select count(*) from public.app_placar(:'ev')) = 0, 'inscrição rejeitada não vê o placar');
reset role;

select tests.como(:semfunc);
set role authenticated;
select tests.ok((select count(*) from public.app_placar(:'ev')) = 0, 'conta sem inscrição continua sem ver o placar');
reset role;

-- ---------------------------------------------------------------------
-- Tempo real
-- ---------------------------------------------------------------------
select set_config('realtime.topic', 'placar:' || :'ev', false);
select tests.como(:pendente);
set role authenticated;
select tests.ok((select count(*) from realtime.messages) > 0, 'inscrito ouve o canal do placar');
reset role;
select tests.como(:rejeitado);
set role authenticated;
select tests.ok((select count(*) from realtime.messages) = 0, 'rejeitado não ouve o canal do placar');
reset role;

-- ---------------------------------------------------------------------
-- Desfazer a 004 volta ao estado da v0.4.1
-- ---------------------------------------------------------------------
\i __DESFAZER__/desfazer_004_placar_inscritos.sql

select tests.como(:pendente);
set role authenticated;
select tests.ok((select count(*) from public.app_placar(:'ev')) = 0, 'após desfazer: inscrito não vê mais o placar');
select tests.ok((select count(*) from realtime.messages) = 0, 'após desfazer: inscrito não ouve mais o canal');
reset role;
select tests.ok(
  not exists (select 1 from pg_proc where proname in ('app_eventos_inscrito', 'app_inscrito_no_evento')),
  'após desfazer: funções novas removidas');
select tests.ok(
  (select count(*) from public.app_conversoes where id = 'd0000000-0000-0000-0000-000000000099') = 1,
  'após desfazer: nenhum dado apagado');

\echo ''
\echo 'Testes do placar para inscritos passaram.'
