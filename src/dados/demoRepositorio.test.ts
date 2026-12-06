import { beforeEach, describe, expect, it } from 'vitest';
import { DemoRepositorio } from './demoRepositorio';

describe('DemoRepositorio (mesmas regras do banco)', () => {
  let repo: DemoRepositorio;
  beforeEach(() => {
    repo = new DemoRepositorio();
  });

  it('recusa senha errada', async () => {
    await expect(repo.entrar('admin@demo', 'errada')).rejects.toThrow('E-mail ou senha incorretos.');
  });

  it('líder não acessa a área de admin', async () => {
    await repo.entrar('lider@demo', 'demo');
    expect(await repo.souAdmin()).toBe(false);
    await expect(repo.eventosSite()).rejects.toThrow(/admins/);
    await expect(repo.pessoas()).rejects.toThrow(/admins/);
  });

  it('líder vê os eventos em que foi escalado', async () => {
    await repo.entrar('lider@demo', 'demo');
    const eventos = await repo.meusEventos();
    expect(eventos.map((e) => e.grupoNome).sort()).toEqual(['Grupo 1', 'Grupo A']);
  });

  it('admin cria impacto, grupo e escala líder', async () => {
    await repo.entrar('admin@demo', 'demo');
    const site = await repo.eventosSite();
    const livre = site.find((e) => !e.appEventoId)!;
    const id = await repo.criarImpacto(livre.id);
    await expect(repo.criarImpacto(livre.id)).rejects.toThrow(/já foi criado/);

    const g = await repo.criarGrupo(id, 'Grupo 1');
    await expect(repo.criarGrupo(id, 'Grupo 1')).rejects.toThrow(/mesmo nome|com esse nome/);

    await repo.definirLider(g.id, 'p-maria');
    const g2 = await repo.criarGrupo(id, 'Grupo 2');
    await expect(repo.definirLider(g2.id, 'p-maria')).rejects.toThrow(/já lidera/);

    const grupos = await repo.grupos(id);
    expect(grupos.find((x) => x.id === g.id)?.liderId).toBe('p-maria');
  });

  it('líder substituído continua vendo o evento', async () => {
    await repo.entrar('admin@demo', 'demo');
    await repo.definirLider('g1', 'p-ana');
    await repo.sair();
    await repo.entrar('lider@demo', 'demo');
    const ev = (await repo.meusEventos()).find((e) => e.grupoId === 'g1');
    expect(ev?.liderAtual).toBe(false);
  });

  it('inscrito vê o evento e o placar, mas não registra', async () => {
    await repo.entrar('missionario@demo', 'demo');
    expect(await repo.meusEventos()).toHaveLength(0);
    const eventos = await repo.eventosComoInscrito();
    expect(eventos.map((e) => e.nome)).toEqual(['Impacto Pilão Arcado']);
    expect((await repo.placar('e1')).length).toBeGreaterThan(0);
    expect(await repo.placar('e3')).toHaveLength(0); // não inscrito neste
  });

  it('quem não é admin, líder nem inscrito não vê placar', async () => {
    await repo.entrar('lider@demo', 'demo');
    await repo.sair();
    await repo.entrar('missionario@demo', 'demo');
    expect(await repo.placar('e3')).toHaveLength(0);
  });

  it('admin define senha provisória, menos de outro admin', async () => {
    await repo.entrar('admin@demo', 'demo');
    await expect(repo.definirSenha('p-joao', 'Ide1234')).resolves.toBeUndefined();
    await expect(repo.definirSenha('p-adm2', 'Ide1234')).rejects.toThrow(/outro admin/);
    await expect(repo.definirSenha('p-joao', '123')).rejects.toThrow(/6 a 72/);
    await expect(repo.definirSenha('u-admin', 'minha123')).resolves.toBeUndefined();
  });

  it('líder não define senha', async () => {
    await repo.entrar('lider@demo', 'demo');
    await expect(repo.definirSenha('p-joao', 'Ide1234')).rejects.toThrow(/admins/);
  });

  it('admin registra conversão em grupo de outro líder, até em evento encerrado', async () => {
    await repo.entrar('admin@demo', 'demo');
    const agora = new Date().toISOString();
    const base = {
      apelido: null, idade: null, whatsapp: null, endereco: 'Rua A', responsavelNome: null,
      responsavelTelefone: null, consentimento: true, registradoEm: agora, atualizadoEm: agora,
    };
    await repo.enviarConversao({ ...base, id: crypto.randomUUID(), eventoId: 'e1', grupoId: 'g2', nome: 'Pelo Admin' });
    await repo.enviarConversao({ ...base, id: crypto.randomUUID(), eventoId: 'e3', grupoId: 'g4', nome: 'Anotado no papel' });
    const placar = await repo.placar('e1');
    expect(placar.find((l) => l.grupoId === 'g2')?.total).toBe(5);
  });
});

