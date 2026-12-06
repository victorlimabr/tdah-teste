# Backend do chat "Foco" — Cloudflare Workers + Gemini Flash (free tier)

Função serverless que guarda a chave do Gemini, aplica rate limit diário por id
anônimo e devolve a resposta do assistente. **Custo zero** nos free tiers:

- Cloudflare Workers: 100.000 requisições/dia grátis.
- Workers KV: leituras/escritas grátis dentro do free tier (usado para o limite diário).
- Gemini API (Google AI Studio): free tier com cota diária de requisições do Flash.

## Arquitetura

```
App Flutter ──HTTP──▶ Cloudflare Worker ──HTTP──▶ Gemini Flash
(sem chave)          (chave + rate limit + prompt)   (LLM)
```

A chave da API **nunca** fica no app. O app só manda: as mensagens, um resumo
anônimo do resultado (opcional, sem PII) e um header `x-anon-id`.

## Pré-requisitos (grátis)

1. Conta Cloudflare (gratuita) e Node.js instalado.
2. `npm install -g wrangler` e `wrangler login`.
3. Chave do Gemini em https://aistudio.google.com/apikey (plano gratuito).

## Passo a passo de deploy

```bash
cd backend

# 1. Cria o KV do rate limit e copia o id para o wrangler.toml ([[kv_namespaces]].id)
wrangler kv namespace create RATE_LIMIT

# 2. Sobe a chave do Gemini como SECRET (não vai para o git nem para o app)
wrangler secret put GEMINI_API_KEY   # cole a chave quando pedir

# 3. Publica
wrangler deploy
```

O deploy imprime a URL pública, algo como:
`https://foco-chat.SEU-SUBDOMINIO.workers.dev` → o endpoint é essa URL + `/chat`
(o Worker aceita POST em qualquer caminho; use `/chat` por clareza).

Para testar localmente: `wrangler dev` (precisa da chave em `.dev.vars`:
`GEMINI_API_KEY=...`).

## Contrato da API

`POST /chat`

Headers: `Content-Type: application/json`, `x-anon-id: <id anônimo do app>`

Body:
```json
{
  "resultContext": "ASRS-18: triagem positiva para sintomas de desatenção",
  "messages": [
    { "role": "assistant", "text": "Oi! ..." },
    { "role": "user", "text": "O que significa desatenção?" }
  ]
}
```

Respostas:
- `200` → `{ "reply": "texto do assistente", "remaining": 7 }`
- `429` → `{ "error": "daily_limit", "remaining": 0 }` (bateu o limite diário)
- `400` / `502` → erro de requisição / falha no LLM

## Como o app chama

Use `HttpChatService` (em `lib/data/services/chat_service.dart`) apontando o
`endpoint` para `https://foco-chat.SEU-SUBDOMINIO.workers.dev/chat`. O
`ChatRepository` gera e persiste o `x-anon-id`. Ver `docs/chat_integration.md`.

## Privacidade (dado de saúde)

- Envie **apenas** o resumo anônimo do resultado — nunca nome, e-mail ou outro identificador.
- O `x-anon-id` é um número aleatório local, não identifica a pessoa.
- Free tiers de LLM podem usar dados para treino. Mitigações: anonimização (acima),
  cap de uso, e deixar claro na **política de privacidade** do app que dúvidas enviadas
  ao assistente são processadas por um provedor de IA terceirizado. Para uso sensível,
  avalie migrar para um endpoint pago com cláusula de não-treinamento na fase 2.

## Segurança

- Guardrails no `SYSTEM_PROMPT` (sincronizar com `system_prompt_pt_br.md`).
- Backstop de crise determinístico no Worker (responde CVV 188 sem chamar o LLM).
- Limites de tamanho (mensagens/caracteres) para proteger a cota.
- Rate limit diário por id anônimo via KV.
