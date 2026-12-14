import { useEffect, useState } from 'react';

type Saude =
  | { estado: 'carregando' }
  | { estado: 'ok'; banco: string }
  | { estado: 'erro'; mensagem: string };

/**
 * Tela inicial provisória: só confirma que front, API e banco conversam.
 * Dia 15: painel, validade, recebimento e assistente.
 */
export function App() {
  const [saude, setSaude] = useState<Saude>({ estado: 'carregando' });

  useEffect(() => {
    fetch('/api/health')
      .then(async (r) => {
        const corpo = (await r.json()) as { banco?: string };
        setSaude({ estado: 'ok', banco: corpo.banco ?? 'desconhecido' });
      })
      .catch(() => setSaude({ estado: 'erro', mensagem: 'API indisponível' }));
  }, []);

  return (
    <main style={{ fontFamily: 'system-ui, sans-serif', padding: 24, maxWidth: 640 }}>
      <h1>Estoque IA</h1>
      <p>Controle de validade, recebimento e assistente de estoque.</p>
      <p role="status" aria-live="polite">
        {saude.estado === 'carregando' && 'Verificando conexão…'}
        {saude.estado === 'ok' && `API no ar · banco ${saude.banco}`}
        {saude.estado === 'erro' && `⚠️ ${saude.mensagem}`}
      </p>
    </main>
  );
}
