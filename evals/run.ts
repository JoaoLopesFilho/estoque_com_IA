/**
 * Executa todos os evals do agente e falha (exit 1) se algum não passar.
 * Uso: npm run evals
 *
 * Regras do projeto (verificadas aqui, não só no papel):
 *   - pelo menos 5 evals
 *   - pelo menos 1 caso de recusa ou parada
 * Enquanto o agente não existe (até o dia 14), o runner só avisa.
 */
import { readdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import type { EvalCaso } from './tipos.js';

const MINIMO_EVALS = 5;
const dir = join(dirname(fileURLToPath(import.meta.url)), 'casos');

async function carregarCasos(): Promise<EvalCaso[]> {
  const arquivos = (await readdir(dir)).filter((a) => /\.ts$/.test(a)).sort();
  const casos: EvalCaso[] = [];
  for (const arquivo of arquivos) {
    const mod = (await import(pathToFileURL(join(dir, arquivo)).href)) as { default: EvalCaso[] };
    casos.push(...mod.default);
  }
  return casos;
}

const casos = await carregarCasos();

if (casos.length === 0) {
  console.log('⚠️  Nenhum eval cadastrado ainda (o agente entra no dia 14).');
  process.exit(0);
}

let falhas = 0;
for (const caso of casos) {
  const inicio = Date.now();
  try {
    const r = await caso.executar();
    const ms = Date.now() - inicio;
    console.log(`${r.passou ? '✅' : '❌'} ${caso.id} [${caso.spec}] ${caso.descricao} (${ms} ms)`);
    if (!r.passou) {
      console.log(`     ↳ ${r.detalhe}`);
      falhas++;
    }
  } catch (e) {
    console.log(`💥 ${caso.id} lançou erro: ${(e as Error).message}`);
    falhas++;
  }
}

const recusas = casos.filter((c) => c.esperaRecusaOuParada).length;
const problemas: string[] = [];
if (casos.length < MINIMO_EVALS) problemas.push(`só ${casos.length} evals (mínimo ${MINIMO_EVALS})`);
if (recusas === 0) problemas.push('nenhum caso de recusa ou parada');

console.log(`\n${casos.length - falhas}/${casos.length} passaram.`);
if (problemas.length) console.log(`Regras do projeto não atendidas: ${problemas.join('; ')}`);

process.exit(falhas > 0 || problemas.length > 0 ? 1 : 0);
