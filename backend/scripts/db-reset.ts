/**
 * Recria o banco do zero e carrega os dados de exemplo.
 * Uso: npm run db:reset   (lê as credenciais do .env)
 */
import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import mysql from 'mysql2/promise';
import { env } from '../src/config/env.js';

const dir = join(dirname(fileURLToPath(import.meta.url)), '..', 'db');

/** O mysql2 não entende "DELIMITER"; convertemos os blocos para comandos únicos. */
function semDelimiter(sql: string): string[] {
  const comandos: string[] = [];
  let delim = ';';
  let atual = '';
  for (const bruta of sql.split('\n')) {
    // tira comentários "-- ..." (linha inteira ou no fim da linha)
    const linha = bruta.replace(/^\s*--.*$/, '').replace(/\s+--\s.*$/, '');
    const m = /^\s*DELIMITER\s+(\S+)\s*$/i.exec(linha);
    if (m?.[1]) {
      delim = m[1];
      continue;
    }
    atual += linha + '\n';
    if (linha.trimEnd().endsWith(delim)) {
      const cmd = atual.trimEnd().slice(0, -delim.length).trim();
      if (cmd) comandos.push(cmd);
      atual = '';
    }
  }
  return comandos;
}

const conn = await mysql.createConnection({
  host: env.DB_HOST,
  port: env.DB_PORT,
  user: env.DB_USER,
  password: env.DB_PASSWORD,
});

for (const arquivo of ['01_schema.sql', '02_dados_exemplo.sql']) {
  const sql = await readFile(join(dir, arquivo), 'utf8');
  for (const cmd of semDelimiter(sql)) await conn.query(cmd);
  console.log(`✔ ${arquivo}`);
}
await conn.end();
console.log('Banco recriado com dados de exemplo.');
