# Backend do chat "Foco" — Cloudflare Workers + Gemini Flash (free tier)

Função serverless que guarda a chave do Gemini, aplica limites diários de uso e
devolve a resposta do assistente. **Custo zero** dentro dos free tiers:

- Cloudflare Workers: 100.000 requisições/dia grátis.
- Cloudflare D1: 100.000 linhas gravadas/dia e 5 milhões lidas/dia grátis. Cada
  mensagem grava até 3 contadores (id, IP, global); recusas não gravam nada.
- Gemini API (Google AI Studio): free tier com cota diária de requisições do Flash.
  O `GLOBAL_DAILY_LIMIT` deve ficar abaixo dessa cota.

> Workers KV **não** é usado: o free tier do KV permite só 1.000 escritas/dia e
> não tem incremento atômico.

## Arquitetura

```
App Flutter ──HTTP──▶ Cloudflare Worker ──HTTP──▶ Gemini Flash
(sem chave)          (chave + limites + prompt)     (LLM)
                            │
                            ▼
                         D1 (contadores diários)
```

A chave da API **nunca** fica no app. O app só manda: as mensagens, o tipo de
teste e a faixa do resultado (opcional, sem PII) e um header `x-anon-id`.

## Pré-requisitos (grátis)

1. Conta Cloudflare (gratuita) e Node.js instalado.
2. `npm install -g wrangler` e `wrangler login`.
3. Chave do Gemini em https://aistudio.google.com/apikey (plano gratuito).

## Passo a passo de deploy

```bash
cd backend

# 1. Cria o banco D1 e copia o database_id para o wrangler.toml ([[d1_databases]])
wrangler d1 create foco-chat

# 2. Cria a tabela de contadores
wrangler d1 execute foco-chat --remote --file=schema.sql

# 3. Sobe a chave do Gemini como SECRET (não vai para o git nem para o app)
wrangler secret put GEMINI_API_KEY   # cole a chave quando pedir

# 4. Confira o GEMINI_MODEL no wrangler.toml (modelos são retirados com o tempo)
#    https://ai.google.dev/gemini-api/docs/models

# 5. Publica
wrangler deploy
```

O deploy imprime a URL pública, algo como
`https://foco-chat.SEU-SUBDOMINIO.workers.dev`. O endpoint é essa URL + `/chat`
(o Worker aceita POST em qualquer caminho; use `/chat` por clareza).

Para testar localmente: `wrangler d1 execute foco-chat --local --file=schema.sql`
e depois `wrangler dev` (com a chave em `.dev.vars`: `GEMINI_API_KEY=...`).

## Contrato da API

`POST /chat`

Headers: `Content-Type: application/json`, `x-anon-id: <16 a 64 caracteres hex>`

Body:
```json
{
  "resultContext": { "test": "asrs18", "positive": true },
  "messages": [
    { "role": "assistant", "text": "Oi! ..." },
    { "role": "user", "text": "O que significa desatenção?" }
  ]
}
```

- `resultContext` é opcional e só aceita `test` = `asrs18` ou `snap18` e
  `positive` booleano. O texto que vai para o modelo é montado no servidor.
- `messages` pode trazer a saudação local do app: o Worker descarta turnos do
  assistente antes da primeira pergunta, une turnos seguidos do mesmo papel e
  mantém os 20 mais recentes. A última mensagem precisa ser do usuário.

Respostas:
- `200` → `{ "reply": "...", "remaining": 7, "limit": 10 }`
  (no backstop de crise vem só `{ "reply": "..." }`)
- `429` → `{ "error": "daily_limit", "remaining": 0, "limit": 10 }` (limite do id ou do IP)
- `503` → `{ "error": "busy" }` (teto global do dia ou cota do Gemini esgotada)
- `400` / `502` / `500` → requisição inválida / falha no LLM / erro interno

## Como o app chama

Use `HttpChatService` (em `lib/data/services/chat_service.dart`) apontando o
`endpoint` para `https://foco-chat.SEU-SUBDOMINIO.workers.dev/chat`. O
`ChatRepository` gera e persiste o `x-anon-id`. Ver `docs/chat_integration.md`.

## Privacidade (dado de saúde)

- Envie **apenas** o tipo de teste e a faixa do resultado, nunca nome, e-mail ou
  outro identificador.
- O `x-anon-id` é um número aleatório local, não identifica a pessoa. O IP é
  usado só como chave de contador do dia e apagado pela limpeza diária.
- Free tiers de LLM podem usar dados para treino. Mitigações: anonimização (acima),
  cap de uso, e deixar claro na **política de privacidade** do app que dúvidas enviadas
  ao assistente são processadas por um provedor de IA terceirizado. Para uso sensível,
  avalie migrar para um endpoint pago com cláusula de não-treinamento na fase 2.

## Segurança

- Guardrails no `SYSTEM_PROMPT` (sincronizar com `system_prompt_pt_br.md`).
- Backstop de crise determinístico **antes** dos limites: responde CVV 188 sem
  chamar o LLM, mesmo para quem já esgotou a cota.
- Resposta bloqueada pelo filtro de segurança do Gemini (ou vazia) vira uma
  mensagem segura com CVV 188 e indicação de profissional.
- Contexto do resultado montado no servidor a partir de valores aceitos: o
  cliente não consegue injetar texto no system prompt.
- Limites diários atômicos por id anônimo, por IP e global; a cota é devolvida
  quando o Gemini falha.
- Chave do Gemini enviada no header `x-goog-api-key`, nunca na URL.
