import { useMemo, useState } from 'react';
import {
  IonBackButton,
  IonBadge,
  IonButtons,
  IonContent,
  IonHeader,
  IonItem,
  IonLabel,
  IonList,
  IonPage,
  IonRefresher,
  IonRefresherContent,
  IonSearchbar,
  IonTitle,
  IonToolbar,
  useIonActionSheet,
  useIonAlert,
  useIonLoading,
  useIonToast,
} from '@ionic/react';
import { peopleOutline } from 'ionicons/icons';
import { repositorio, type Pessoa } from '../../dados';
import { traduzirErro } from '../../dados/erros';
import { useSessao } from '../../sessao/SessaoContext';
import { useCarregar } from '../../util/useCarregar';
import { iniciais, normalizar } from '../../util/formatar';
import { Carregando, ErroCarregar, Vazio } from '../../componentes/Estado';
import './Admin.css';

/** Senha fácil de ditar no campo: "Ide" + 4 números. */
export function sugerirSenha(): string {
  const n = new Uint32Array(1);
  crypto.getRandomValues(n);
  return `Ide${String((n[0] ?? 0) % 10000).padStart(4, '0')}`;
}

/** Admin: pessoas com conta no site. Daqui o admin define senha provisória para quem esqueceu. */
export default function Pessoas() {
  const { usuario } = useSessao();
  const [busca, setBusca] = useState('');
  const [acoes] = useIonActionSheet();
  const [alerta] = useIonAlert();
  const [toast] = useIonToast();
  const [carregar, pararCarregar] = useIonLoading();
  const { dados, carregando, erro, recarregar } = useCarregar(() => repositorio.pessoas(), []);

  const filtradas = useMemo(() => {
    const termo = normalizar(busca.trim());
    if (!termo) return dados ?? [];
    return (dados ?? []).filter((p) => normalizar(`${p.nome} ${p.email ?? ''} ${p.cidade ?? ''}`).includes(termo));
  }, [dados, busca]);

  function opcoes(p: Pessoa) {
    const outroAdmin = p.adminApp && p.id !== usuario?.id;
    void acoes({
      header: p.nome,
      subHeader: outroAdmin ? 'Admin: só ele mesmo pode trocar a própria senha.' : (p.email ?? undefined),
      buttons: [
        ...(outroAdmin ? [] : [{ text: 'Definir senha provisória', handler: () => pedirSenha(p) }]),
        { text: 'Fechar', role: 'cancel' },
      ],
    });
  }

  function pedirSenha(p: Pessoa) {
    void alerta({
      header: 'Senha provisória',
      message: `Nova senha para ${p.nome}. A senha antiga deixa de valer. Passe a nova só para a própria pessoa.`,
      inputs: [{ name: 'senha', type: 'text', value: sugerirSenha(), attributes: { maxlength: 72, autocapitalize: 'off' } }],
      buttons: [
        { text: 'Cancelar', role: 'cancel' },
        {
          text: 'Definir',
          handler: (v: { senha?: string }) => {
            const senha = (v.senha ?? '').trim();
            if (senha.length < 6) {
              void toast({ message: 'A senha precisa ter pelo menos 6 caracteres.', duration: 2500, color: 'danger', position: 'top' });
              return false;
            }
            void definir(p, senha);
            return true;
          },
        },
      ],
    });
  }

  async function definir(p: Pessoa, senha: string) {
    await carregar({ message: 'Definindo senha…' });
    try {
      await repositorio.definirSenha(p.id, senha);
      await pararCarregar();
      mostrarSenha(p, senha);
    } catch (e) {
      await pararCarregar();
      void toast({ message: traduzirErro(e, 'definir a senha').message, duration: 3500, color: 'danger', position: 'top' });
    }
  }

  function mostrarSenha(p: Pessoa, senha: string) {
    const texto = `Olá, ${p.nome.split(' ')[0]}! Sua senha provisória do app Ide ao Sertão é: ${senha}\nEntre com o seu e-mail ${p.email ?? ''} e essa senha.`;
    const zap = p.telefone ? `https://wa.me/55${p.telefone.replace(/\D/g, '').replace(/^55/, '')}?text=${encodeURIComponent(texto)}` : null;
    void alerta({
      header: 'Senha definida',
      message: `${p.nome} já pode entrar com: ${senha}`,
      buttons: [
        {
          text: 'Copiar',
          handler: () => {
            void navigator.clipboard
              .writeText(texto)
              .then(() => toast({ message: 'Mensagem copiada.', duration: 1800, color: 'success', position: 'top' }));
          },
        },
        ...(zap ? [{ text: 'Enviar no WhatsApp', handler: () => void window.open(zap, '_blank') }] : []),
        { text: 'OK', role: 'cancel' },
      ],
    });
  }

  return (
    <IonPage>
      <IonHeader>
        <IonToolbar>
          <IonButtons slot="start">
            <IonBackButton defaultHref="/admin" text="" />
          </IonButtons>
          <IonTitle>Pessoas</IonTitle>
        </IonToolbar>
        <IonToolbar>
          <IonSearchbar
            placeholder="Buscar por nome, e-mail ou cidade"
            value={busca}
            debounce={150}
            onIonInput={(e) => setBusca(String(e.detail.value ?? ''))}
          />
        </IonToolbar>
      </IonHeader>
      <IonContent>
        <IonRefresher slot="fixed" onIonRefresh={(e) => void recarregar().finally(() => e.detail.complete())}>
          <IonRefresherContent />
        </IonRefresher>
        {carregando && !dados && <Carregando />}
        {erro && !dados && <ErroCarregar mensagem={erro} tentar={() => void recarregar()} />}
        {dados && dados.length === 0 && <Vazio icone={peopleOutline} titulo="Ninguém cadastrado ainda" />}
        {dados && dados.length > 0 && (
          <>
            <p className="ias-secao" style={{ marginTop: 16 }}>
              Toque em alguém para definir uma senha provisória
            </p>
            {filtradas.length === 0 ? (
              <div className="ias-vazio">
                <p>Ninguém encontrado. A pessoa precisa ter conta no site da missão.</p>
              </div>
            ) : (
              <IonList inset lines="full" className="admin-lista">
                {filtradas.map((p) => (
                  <IonItem key={p.id} button detail={false} onClick={() => opcoes(p)}>
                    <div className="ias-avatar" slot="start" style={{ marginInlineEnd: 12 }}>
                      {iniciais(p.nome)}
                    </div>
                    <IonLabel>
                      <h2>{p.nome}</h2>
                      <p>{[p.email, p.cidade].filter(Boolean).join(' · ')}</p>
                    </IonLabel>
                    {p.adminApp && (
                      <IonBadge color="secondary" slot="end">
                        Admin
                      </IonBadge>
                    )}
                  </IonItem>
                ))}
              </IonList>
            )}
          </>
        )}
        <div style={{ height: 24 }} />
      </IonContent>
    </IonPage>
  );
}
