import mysql from 'mysql2/promise';
import { env } from '../config/env.js';

/** Pool de conexões com o MySQL. Criado uma vez e reaproveitado. */
export const pool = mysql.createPool({
  host: env.DB_HOST,
  port: env.DB_PORT,
  user: env.DB_USER,
  password: env.DB_PASSWORD,
  database: env.DB_NAME,
  connectionLimit: 10,
  decimalNumbers: true, // DECIMAL vem como number, não string
  timezone: 'local',
});

/** Testa se o banco responde. Usado pelo /api/health. */
export async function pingDatabase(): Promise<boolean> {
  try {
    await pool.query('SELECT 1');
    return true;
  } catch {
    return false;
  }
}
