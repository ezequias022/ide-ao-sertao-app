-- =====================================================================
-- DESFAZER a migration 005: remove a função de senha provisória e o
-- registro das trocas (estado da versão 0.5.0).
-- As senhas que já foram trocadas continuam valendo.
-- =====================================================================

begin;

drop function if exists public.app_definir_senha(uuid, text);
drop table if exists public.app_senhas_redefinidas;

commit;
