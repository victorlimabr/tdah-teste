-- Contadores de uso diário do chat (rate limit). Aplicar com:
--   wrangler d1 execute foco-chat --remote --file=schema.sql
-- k   = chave do contador ("a:<id anônimo>:<dia>", "ip:<ip>:<dia>", "g:<dia>")
-- day = dia (yyyy-mm-dd, horário de Brasília), usado na limpeza diária
-- n   = mensagens contadas no dia
CREATE TABLE IF NOT EXISTS usage (
  k   TEXT PRIMARY KEY,
  day TEXT NOT NULL,
  n   INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS usage_day ON usage (day);
