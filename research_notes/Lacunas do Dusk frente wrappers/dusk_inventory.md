# Inventário do Dusk frente a wrappers SOTA

> Data da análise: 2026-11-28
> Escopo: leitura estática do repositório `/home/micelio/git/Dusk` (código, testes, fixtures, docs e exemplos).
> Nenhum teste foi executado e nenhum arquivo do projeto foi alterado. Contagens foram feitas por `grep`/`find`; nomes de eventos e rotas oficiais vêm do conhecimento da API v10 do Discord, sem chamada de rede.

## Resumo executivo

O Dusk é hoje um **cliente REST de baixo nível com Gateway e Voice experimentais**, não um wrapper de alto nível comparável a discord.js, discord.py, hikari ou serenity. A base é limpa e modular, e há uma cobertura ampla de rotas REST (241 rotas, além do helper `route`), mas a maior parte das rotas devolve `Hash` cru, não há upload multipart, não há paginação, a camada de interações é só um conjunto de builders e a voz só transmite áudio, sem receber, sem `SPEAKING` e sem DAVE/E2EE.

Números que resumem o estado:

| Indicador | Valor | Evidência |
|---|---:|---|
| Módulos em `lib/` | 72 | `lib/Dusk/**/*.rakumod` |
| Linhas em `lib/` | 5.557 | contagem do diretório |
| Declarações de método em `Rest/Endpoint/` | 242 (241 rotas + helper `route`) | `lib/Dusk/Rest/Endpoint/*.rakumod`; `Base.rakumod:21` |
| Rotas com modelo tipado | 5 de 241 | `Channel.rakumod:93`, `:226`; `Guild.rakumod:139`; `Application.rakumod:31`, `:202` |
| Classes de evento Gateway | 54 | `lib/Dusk/Event/Events.rakumod:23-280` |
| Eventos expostos no Dispatcher | 46 de 54 | `lib/Dusk/Gateway/Dispatcher.rakumod:32-102` |
| Arquivos de teste | 49 | `t/*.t` |
| Fixtures oficiais / live | 62 / 11 | `t/fixtures/official`, `t/fixtures/live` |
| Endpoints sem teste no `t/02` | 34 de 241 | diff entre métodos e `t/02-endpoint.t` |

Legenda: ✅ presente e utilizável; 🟡 parcial, raso ou não conectado ao fluxo principal; ❌ ausente.

### O que já existe e funciona

| Recurso | Estado | Evidência |
|---|---|---|
| Catálogo REST amplo (canais, guilds, aplicações, webhooks, invites, stage, automod) | ✅ | `Rest/Endpoint.rakumod:13-23`; 241 rotas |
| Rate limit por bucket com fila e reset | ✅ | `RateLimiter.rakumod:14-90` |
| Modelos base (`User`, `Channel`, `Message`, `Guild`, `Member`, `Role`, `Embed`, `Webhook` etc.) | ✅ | `lib/Dusk/Model/` |
| Erros tipados 401/403/404/APIError | ✅ | `Error.rakumod:9-29` |
| Gateway: connect, Identify, heartbeat, ACK, zumbi, resume em OP 7/9 | ✅ | `Connection.rakumod:69-131`, `167-209`; `Heartbeat.rakumod:18-38` |
| Dispatcher com 46 atalhos tipados | ✅ | `Dispatcher.rakumod:32-102` |
| Cache em memória de guilds/canais/usuários/mensagens | ✅ | `Cache.rakumod:47-129` |
| Voz: handshake, UDP discovery, envio RTP cifrado, ffmpeg/Opus | ✅ | `Voice/Gateway.rakumod:106-128`; `Voice/UDP.rakumod:23-86`; `Voice/Audio.rakumod:80-125` |
| Builders de comandos, respostas, botões/selects/modais V1 | ✅ | `Interaction/Command.rakumod:52-88`; `Interaction/Response.rakumod:35-66`; `Component.rakumod:41-123` |
| Fixtures oficiais e live + suíte de 49 arquivos | ✅ | `t/fixtures/`; `t/` |

---

## 1. REST

### 1.1 Cobertura de endpoints

O catálogo é amplo: 241 rotas distribuídas em 11 roles, agregadas por `Dusk::Rest::Endpoint` (`lib/Dusk/Rest/Endpoint.rakumod:13-23`). Os maiores blocos são Guild (99 métodos), Channel (46), Application (31), Webhook (22) e Misc (20).

| Área | Status | Evidência |
|---|---|---|
| Rotas de canais, mensagens, reações, pins, threads, polls | ✅ | `lib/Dusk/Rest/Endpoint/Channel.rakumod:5-347` |
| Guilds, membros, roles, bans, emojis, stickers, templates, onboarding, incident actions, soundboard | ✅ | `lib/Dusk/Rest/Endpoint/Guild.rakumod:9-744` |
| Aplicações, comandos, emojis de aplicação, entitlements, SKUs, subscriptions, OAuth2 | ✅ | `lib/Dusk/Rest/Endpoint/Application.rakumod:5-239` |
| Webhooks: CRUD, execute, GitHub, Slack, mensagens | ✅ | `lib/Dusk/Rest/Endpoint/Webhook.rakumod:5-166` |
| Convites, lobbies, sticker packs, voice regions, gateway | ✅ | `lib/Dusk/Rest/Endpoint/Misc.rakumod:5-147` |
| AutoMod, eventos agendados, stage instances, entitlements | ✅ | `AutoModeration.rakumod:5-23`, `ScheduledEvent.rakumod:5-23`, `StageInstance.rakumod:5-19`, `Entitlement.rakumod:5-15` |
| Precisão de algumas rotas | 🟡 | há rotas duplicadas/geradas com sufixo `X2`/`X3` (`Channel.rakumod:33-47`, `Webhook.rakumod:54-87`) e pelo menos uma rota suspeita: `PATCH /guilds/{guild.id}/templates/{code}` (`Guild.rakumod:531-537`), quando a rota oficial de edição de template não leva `guild.id` |
| Rotas "v2" | 🟡 | `post-applications-commands-v2` e `get-applications-guilds-commands-v2` apontam para os mesmos paths das rotas normais (`Guild.rakumod:579-592`) |

**Declarado vs real:** o CHANGELOG fala em “219 REST API v10 endpoint methods” (`CHANGELOG.md:52`), mas o código tem 241 rotas. O PRD diz que novos endpoints não são objetivo (`docs/PRD.md:11`), então o catálogo cresceu fora do escopo documentado.

### 1.2 Rate limiting

| Capacidade | Status | Evidência |
|---|---|---|
| Bucket por rota normalizada (remove snowflake e query) | ✅ | `lib/Dusk/Rest/RateLimiter.rakumod:84-90` |
| Reuso do `x-ratelimit-bucket` devolvido pelo servidor | ✅ | `lib/Dusk/Rest/Client.rakumod:107-110`, `116-121` |
| Fila por bucket com reset | ✅ | `RateLimiter.rakumod:14-62` |
| Limpeza de buckets ociosos | ✅ | `RateLimiter.rakumod:73-75`, `132-139` |
| Rate limit global | 🟡 | o caminho mock trata `body.global` (`Client.rakumod:67-74`), mas o caminho Cro real só espera `retry-after` e **não chama `global-wait`** (`Client.rakumod:123-126`) |
| Leitura de `x-ratelimit-global` | ❌ | `RateLimiter.rakumod:64-70` lê apenas limit/remaining/reset-after |
| Exceção `Dusk::Error::RateLimit` | ❌ | a classe existe (`lib/Dusk/Error.rakumod:3-7`), mas não é lançada em lugar nenhum; após esgotar tentativas o cliente lança `APIError` (`Client.rakumod:147-157`) |

### 1.3 Retries e tratamento de erro

| Capacidade | Status | Evidência |
|---|---|---|
| Retry em 429 | ✅ | até 3 tentativas (`Client.rakumod:52`, `92`, `123-126`) |
| Backoff exponencial/jitter | ❌ | espera fixa pelo `retry-after` (`Client.rakumod:124-125`) |
| Retry em 5xx | ❌ | qualquer status diferente de 429 é tratado como sucesso e depois vira `APIError` (`Client.rakumod:127-129`, `155-157`) |
| Retry em erro de rede | ❌ | erro não-Cro é relançado imediatamente (`Client.rakumod:131-133`) |
| Timeout configurável | 🟡 | timeout fixo de 30 s (`Client.rakumod:81-89`) |
| Proxy configurável | ❌ | não há opção no construtor (`Client.rakumod:18-24`, `81-89`) |
| Autenticação | 🟡 | apenas `Bot <token>` (`Client.rakumod:41`); não há Bearer/OAuth2 |
| Erros tipados 401/403/404/APIError | ✅ | `lib/Dusk/Error.rakumod:9-29`; `Client.rakumod:147-157` |

### 1.4 Uploads e multipart

**Ausente.** `Dusk::Rest::Route` só carrega `%.body` Hash (`lib/Dusk/Rest/Route.rakumod:5-8`), e o `Client` só envia `body => $route.body` como JSON (`lib/Dusk/Rest/Client.rakumod:100-102`). Não há `multipart/form-data`, `files[n]`, `payload_json` nem streaming de anexos em `lib/`.

O próprio repositório contorna a limitação: o smoke test de upload usa `curl` em vez da biblioteca (`smoke/smoke-05-file-upload.raku:18-28`). Isso impede enviar arquivos, avatares, banners, emojis e stickers pela API pública.

### 1.5 Embeds

| Capacidade | Status | Evidência |
|---|---|---|
| Modelo de embed | ✅ | `lib/Dusk/Model/Embed.rakumod:6-18` |
| Conversão de cor hexadecimal | ✅ | `Embed.rakumod:27`; `JSONTraits.rakumod:21-22` |
| Builder de embed | ❌ | `Embed` não tem `to-hash`; termina em `from-json` (`Embed.rakumod:38`) |
| Envio tipado | 🟡 | `Response.reply` aceita `:@embeds`, mas espera hashes crus (`Interaction/Response.rakumod:35-40`) |

Na prática o usuário monta o Hash do embed à mão. Não há validação de limites (título, descrição, 25 fields etc.).

### 1.6 Webhooks

| Capacidade | Status | Evidência |
|---|---|---|
| CRUD e execute | ✅ | `lib/Dusk/Rest/Endpoint/Webhook.rakumod:5-166` |
| Execute com `wait=true` | ❌ | `post-webhooksX2` aceita apenas `*%body` (`Webhook.rakumod:145-151`); não há query |
| `thread_id`, `with_components` | ❌ | idem |
| Verificação de assinatura de webhook de entrada | ❌ | não há módulo de verificação; `Application.verify-key` é só um campo (`Model/Application.rakumod:16`) |
| Upload de arquivos via webhook | ❌ | bloqueado pela ausência de multipart (item 1.4) |

O nome `post-webhooks` usa parâmetros `application-id`/`interaction-token` (`Webhook.rakumod:137-143`), enquanto a documentação chama com `webhook-id`/`webhook-token` (`docs/API_REFERENCE.md:216-220`). A rota funciona, mas a assinatura pública confunde.

### 1.7 Paginação e query strings

**Praticamente ausente.** O helper `route()` sabe montar query (`lib/Dusk/Rest/Endpoint/Base.rakumod:21-25`), mas apenas `Entitlement.rakumod:5-7` e `ScheduledEvent.rakumod:5-11` passam `:query`; as demais rotas montam o path manualmente. As rotas que mais precisam de paginação não aceitam parâmetros:

- `get-channels-messages(channel-id)` não aceita `limit`, `before`, `after`, `around` (`Channel.rakumod:104-109`).
- `get-guilds-members(guild-id)` não aceita `limit`, `after` (`Guild.rakumod:213-218`).
- `get-guilds-bans(guild-id)` não aceita `limit`, `before`, `after` (`Guild.rakumod:164-169`).
- `get-guilds-audit-logs(guild-id)` não aceita `user_id`, `action_type`, `before`, `after`, `limit` (`Guild.rakumod:143-148`).
- `get-channels-threads-archived-*` não aceita `before`, `limit` (`Channel.rakumod:160-179`).

Além disso, o helper não faz URL-encoding e serializa `False` como a string `"False"` (`Base.rakumod:23-24`), o que produz `with_user_count=False` em vez de `false` (`ScheduledEvent.rakumod:6`).

### 1.8 Modelos tipados

**5 rotas em 241** declaram `target-model`: `get-channel` (`Channel.rakumod:89-94`), `post-channels-messages` (`Channel.rakumod:221-227`), `get-guild` (`Guild.rakumod:135-140`), `get-applications-me` (`Application.rakumod:26-32`) e `get-application` (`Application.rakumod:197-203`). O helper `bot-user()` adiciona mais uma (`Client.rakumod:162-170`). Todo o resto devolve `Hash`/`Array` cru.

Os modelos existentes são rasos:

| Modelo | Campos | Evidência |
|---|---:|---|
| `Guild` | 7 | `lib/Dusk/Model/Guild.rakumod:6-12` (sem `icon`, `features`, `roles` tipadas, `premium_tier`, `nsfw_level` etc.) |
| `Message` | 13 | `lib/Dusk/Model/Message.rakumod:5-17` (sem `poll`, `reactions`, `mentions`, `reference`, `thread`, `sticker_items`, `guild_id`, `member`) |
| `Channel` | 15 | `lib/Dusk/Model/Channel.rakumod:5-19` (sem `available_tags`, `applied_tags`, `default_forum_layout`, `thread_metadata`, `flags`) |
| `User` | 6 | `lib/Dusk/Model/User.rakumod:6-11` |
| `Role` | 10 | `lib/Dusk/Model/Role.rakumod:5-14`; `permissions` é `Str`, não bitfield (`Role.rakumod:12`) |
| `Member` | 12 | `lib/Dusk/Model/Member.rakumod:7-18`; vários atributos sem tipo (`$.nick`, `$.flags`, `$.permissions`) |

A hidratação é genérica via `jmap`, que só troca `_` por `-`, descarta `null` e devolve valores sem validação (`lib/Dusk/Util/JSONTraits.rakumod:7-27`). Não há schema, coercion de snowflake, validação de faixas nem modelos de união por tipo de canal/mensagem.

**Bug concreto de hidratação:** `Dusk::Model::Component.new` lê `%args<custom_id>` (`Component.rakumod:23`), mas `jmap` já converteu a chave para `custom-id` (`JSONTraits.rakumod:16-18`). Resultado: componentes hidratados diretamente via `Component.from-json` (por exemplo, o botão de uma interação) perdem o `custom_id`. Botões aninhados em action rows de uma mensagem escapam por acidente, porque são passados crus em `%args<components>` (`Component.rakumod:16`). O teste `t/01-models.t` verifica o label do botão, mas não o `custom_id` (`t/01-models.t:31-38`).

---

## 2. Gateway

### 2.1 Intents

Cobertura completa dos 20 intents conhecidos, incluindo os privilegiados e os de polls (`lib/Dusk/Gateway/Intents.rakumod:16-35`). Há presets `DEFAULT_INTENTS` e `ALL_NON_PRIVILEGED` (`Intents.rakumod:38-44`). Status: ✅.

### 2.2 Identify, sharding e compressão

| Capacidade | Status | Evidência |
|---|---|---|
| Identify com token/intents/properties | ✅ | `lib/Dusk/Gateway/Connection.rakumod:167-181` |
| `shard` / `shard_count` no Identify | ❌ | payload não inclui shard (`Connection.rakumod:168-179`) |
| Shard manager / múltiplas conexões | ❌ | não há classe de shard; `WarMode` é cache, não gateway (`Cache/WarMode.rakumod:5-6`) |
| Uso de `GET /gateway/bot` para obter `shards`/`max_concurrency` | ❌ | endpoint existe (`Misc.rakumod:40-45`), mas nenhum consumidor |
| Presença inicial (`presence`, `status`, `activities`) | ❌ | Identify não envia presença (`Connection.rakumod:168-179`) |
| Compressão (`zlib-stream`/zstd) | ❌ | URL sem `compress` (`Connection.rakumod:46`) |

### 2.3 Heartbeat, reconnect e resume

| Capacidade | Status | Evidência |
|---|---|---|
| Heartbeat periódico | ✅ | `lib/Dusk/Gateway/Heartbeat.rakumod:18-29` |
| Atualização de sequência por dispatch | ✅ | `Connection.rakumod:86-87` |
| ACK e detecção de zumbi | ✅ | `Heartbeat.rakumod:18-29`, `36-38`; `Connection.rakumod:99-101`, `183-189` |
| Jitter no primeiro heartbeat | ❌ | `Heartbeat.rakumod:20` usa intervalo fixo |
| Resume em OP 7/9 | 🟡 | `Connection.rakumod:109-118`, `199-209` |
| Resume após queda de rede/close anormal | ❌ | `CATCH` apenas quebra a promise e encerra o Supplier (`Connection.rakumod:122-127`) |
| Reconnect limpo | 🟡 | `!reconnect` fecha o socket e chama `self.connect()` de dentro do handler, sem encerrar explicitamente o `react` anterior (`Connection.rakumod:191-197`) |
| `connect()` aguarda READY | 🟡 | a promise é mantida assim que o WebSocket abre, antes do READY (`Connection.rakumod:74-76`) |

### 2.4 Cache de estado

O cache é opcional e desconectado da `Connection`: o usuário precisa chamar `$cache.listen($dispatcher)` manualmente (`lib/Dusk/Cache.rakumod:21`, `101`). Ele guarda apenas quatro coleções: guilds, channels, users e uma lista de mensagens (`Cache.rakumod:29-32`).

| Capacidade | Status | Evidência |
|---|---|---|
| Guild/Channel/User por ID | ✅ | `Cache.rakumod:47-86` |
| Mensagens com limite | 🟡 | array com `shift` (não é LRU real) (`Cache.rakumod:62-68`) |
| Membros, roles, presences, voice states, emojis, threads | ❌ | não há coleções (`Cache.rakumod:29-32`) |
| Message update/delete | ❌ | `listen` só trata `MESSAGE_CREATE` (`Cache.rakumod:119-123`) |
| Member remove/update, role update, channel pins | ❌ | `listen` cobre 7 eventos (`Cache.rakumod:101-129`) |
| Resync após RESUME | ❌ | não há tratamento de `RESUMED`/`GUILD_CREATE` de reconciliação |
| TTL/sweep configurável | ❌ | só limite de mensagens (`Cache.rakumod:36`) |

### 2.5 Dispatcher e cobertura de eventos

O Dispatcher expõe 46 métodos `on-*` para 54 classes de evento (`Dispatcher.rakumod:32-102`; `Events.rakumod:23-280`). Oito classes existem, mas não têm atalho no Dispatcher:

`ChannelPinsUpdate`, `InviteCreate`, `InviteDelete`, `MessageReactionRemoveEmoji`, `ThreadListSync`, `ThreadMemberUpdate`, `ThreadMembersUpdate`, `WebhooksUpdate`.

Ainda assim é possível ouvi-las via `dispatcher.on('EVENT_NAME')` (`Dispatcher.rakumod:28-30`), mas a API “tipada” prometida no README não cobre esses casos.

**Tipos de evento do Gateway v10 sem classe correspondente** (lista conhecida, não exaustiva):

- `APPLICATION_COMMAND_PERMISSIONS_UPDATE`
- `GUILD_SCHEDULED_EVENT_CREATE`, `_UPDATE`, `_DELETE`, `_USER_ADD`, `_USER_REMOVE`
- `GUILD_SOUNDBOARD_SOUND_CREATE`, `_UPDATE`, `_DELETE`, `GUILD_SOUNDBOARD_SOUNDS_UPDATE`
- `MESSAGE_POLL_VOTE_ADD`, `MESSAGE_POLL_VOTE_REMOVE`
- `VOICE_CHANNEL_EFFECT_SEND`, `VOICE_CHANNEL_START_TIME_UPDATE`, `VOICE_CHANNEL_STATUS_UPDATE`
- `GUILD_JOIN_REQUEST_CREATE`, `_UPDATE`, `_DELETE`
- `SUBSCRIPTION_CREATE`, `_UPDATE`, `_DELETE`
- `INTEGRATION_CREATE`, `_UPDATE`, `_DELETE`
- `GUILD_MEMBERS_CHUNK`
- `EMBEDDED_ACTIVITY_UPDATE`

Vários eventos existentes também devolvem estruturas cruas em vez de modelos: `AutoModerationActionExecution.action` é `Hash` (`Events.rakumod:197-203`), `MessageReactionRemoveEmoji.emoji` é `Hash` (`:247-252`), `ThreadListSync.threads` e `ThreadMembersUpdate.added_members` são listas cruas (`:255-274`).

---

## 3. Interações

| Capacidade | Status | Evidência |
|---|---|---|
| Builder de slash command | 🟡 | `lib/Dusk/Interaction/Command.rakumod:52-88` |
| Opções básicas (string, integer, boolean, user, channel, role, mentionable, number, attachment) | ✅ | `Command.rakumod:40-50` |
| Subcomandos | 🟡 | só um nível (`add-sub-command`), sem subcommand group (`Command.rakumod:70-78`) |
| Choices estáticas | ✅ | `Command.rakumod:57-68` |
| Autocomplete | ❌ | a constante `TYPE_AUTOCOMPLETE` existe (`Response.rakumod:30`), mas não há builder de resposta nem flag de autocomplete |
| Context menus (USER/MESSAGE) | 🟡 | tipos existem (`Command.rakumod:36-37`), mas `description` é obrigatória (`:52-53`) e sempre incluída no payload (`:80-87`), o que é inválido para context menus |
| `default_member_permissions`, `contexts`, `integration_types` | ❌ | não há campos no builder |
| Localização/i18n | ❌ | só campos `locale`/`guild-locale` no modelo (`Model/Interaction.rakumod:18-19`) |
| Modals | 🟡 | modal V1 com `text-input` (`Response.rakumod:64-66`; `Component.rakumod:90-105`); sem modais V2 (label/select/upload) |
| Botões e selects | 🟡 | buttons, link, string/user/role/channel select (`Component.rakumod:45-123`); sem botão premium/SKU |
| Mentionable select | ❌ | constante existe (`Component.rakumod:27`), builder não |
| `channel_types`, `default_values`, `min/max` completos | ❌ | builders de select só aceitam placeholder/min/max (`Component.rakumod:107-123`) |
| Components v2 (`section`, `text display`, `thumbnail`, `media gallery`, `separator`, `file upload`, `label`) | ❌ | não há builders |
| Respostas: reply, ephemeral, defer, defer-update, update, modal | ✅ | `Response.rakumod:35-66` |
| Follow-ups | ❌ | só rota webhook de baixo nível (`Webhook.rakumod:145-151`); não há helper |
| Editar/apagar resposta original | 🟡 | rotas `patch-webhooks-messagesoriginal`, `delete-webhooks-messagesoriginal` (`Webhook.rakumod:5-12`, `89-95`) |
| Verificação de permissões | ❌ | não há calculadora nem checks; permissões e roles ficam como `Str`/`Any` cru (`Member.rakumod:10/17`, `Role.rakumod:12`, `Interaction.rakumod:17`) |
| Tipos de interação (PING, APPLICATION_COMMAND, COMPONENT, AUTOCOMPLETE, MODAL_SUBMIT) | ❌ | não há enum; `Interaction.type` é `Int` (`Model/Interaction.rakumod:8`) e o exemplo usa `2` literal (`examples/04-slash-commands.raku:52`) |
| Roteamento persistente de componentes (custom_id → handler) | ❌ | só builders; nenhuma view/collector/router |
| Cooldowns, converters, checks, error handler | ❌ | nada equivalente |

O fluxo de interação documentado está quebrado em vários pontos:

- `Response.reply` é posicional (`Response.rakumod:35`), mas o exemplo chama `reply(content => ..., ephemeral => ...)` (`examples/04-slash-commands.raku:63-66`).
- `Response.reply` devolve um `Hash`, mas o exemplo chama `.to-hash` (`examples/04-slash-commands.raku:72`).
- O exemplo usa `$client.rest`, `$client.dispatcher` e `$client.connect()` (`examples/04-slash-commands.raku:37`, `49`, `91`), que não existem em `Dusk::Rest::Client` (`lib/Dusk/Rest/Client.rakumod:10-16`, `162-171`).
- O registro passa `body => $cmd.to-hash` (`examples/04-slash-commands.raku:31-34`), mas `post-applications-commands` já trata `*%body` (`Application.rakumod:150-156`), então o payload vira `{"body": {...}}`.

---

## 4. Voz

| Capacidade | Status | Evidência |
|---|---|---|
| Handshake WebSocket (Hello/Ready/Session Description) | ✅ | `lib/Dusk/Voice/Gateway.rakumod:106-128` |
| UDP IP Discovery | ✅ | `lib/Dusk/Voice/UDP.rakumod:23-86` |
| Envio RTP + criptografia xsalsa20_poly1305 | ✅ | `lib/Dusk/Voice/Crypto.rakumod:66-79`; `Voice/Client.rakumod:83-90` |
| xchacha20_poly1305_rtpsize | 🟡 | implementado (`Crypto.rakumod:85-112`), mas não usado: `Client.play` chama `encrypt-frame`, não `encrypt-frame-xchacha` (`Client.rakumod:83`) |
| Negociação de modo (`@!modes`) | ❌ | `send-select-protocol` hardcode `xsalsa20_poly1305` (`Gateway.rakumod:143-155`), ignorando os modos oferecidos em OP 2 |
| OP 5 SPEAKING | ❌ | a constante existe (`Gateway.rakumod:13`), mas nunca é enviada; `play` só cifra e envia UDP (`Client.rakumod:80-95`) |
| Recebimento de áudio | ❌ | o UDP só faz `recv` no discovery (`UDP.rakumod:63-68`); depois só `send-frame` (`:89-95`) |
| Decriptação de RTP | ❌ | não há função de decrypt |
| DAVE/E2EE | ❌ | só libsodium xsalsa/xchacha (`Crypto.rakumod:6-35`); não há negociação DAVE |
| Opus/ffmpeg | ✅ | `Voice/Audio.rakumod:80-125` |
| Fila/streams/jitter buffer | ❌ | `play` cifra e dorme 20 ms por frame (`Client.rakumod:79-95`); sem fila, timestamp real ou múltiplos SSRC |
| Resume de voz | ❌ | `OP_RESUME` é declarado (`Gateway.rakumod:15`), mas nunca usado |
| Mute/deaf/leave | 🟡 | `join-voice-channel` no Gateway principal (`Connection.rakumod:142-153`); não há `leave` de voz dedicado |

**Risco funcional:** o Discord exige `OP 5 SPEAKING` antes de aceitar áudio. Como a biblioteca nunca envia esse opcode, o fluxo `connect().play()` tende a não produzir áudio audível, mesmo com o UDP e a criptografia corretos. O exemplo `examples/voice-smoke/lib/VoiceSmokeHelper.rakumod:228-252` envia `speaking` manualmente, confirmando que a biblioteca não faz isso.

O README anuncia “encryption (`xchacha20_poly1305`)” (`README.md:47`, `51`), mas o caminho usado é xsalsa (`Client.rakumod:83`). A função xchacha existe e é testada isoladamente (`t/17-voice-crypto.t:32-89` testa apenas `encrypt-frame`), mas não está integrada.

---

## 5. Outras APIs v10

| Recurso | Status | Evidência |
|---|---|---|
| Polls | 🟡 | rotas `GET /channels/{id}/polls/{message}/answers/{answer}` e `POST .../expire` (`Channel.rakumod:139-144`, `254-260`); modelo `Poll` (`Model/Poll.rakumod:1-40`); **sem eventos de voto** e sem builder de criação |
| Forums e media channels | ❌/🟡 | `ChannelType` para em `GuildStageVoice` (`Enum.rakumod:17-28`); não há `Forum` (15) nem `Media` (16); `Channel` não tem `available_tags`/`applied_tags` (`Model/Channel.rakumod:5-19`) |
| Threads | 🟡 | rotas de criação/listagem/membros (`Channel.rakumod:146-179`, `270-276`, `334-340`); eventos `ThreadListSync`/`ThreadMember*` (`Events.rakumod:255-274`), mas **não expostos no Dispatcher**; não há modelo `ThreadMetadata`/`ThreadMember` |
| AutoMod | ✅/🟡 | CRUD (`Guild.rakumod:150-162`, `434-441`, `594-600`); modelo `AutoModRule`; eventos `AutoModerationRule*` e `ActionExecution` (`Events.rakumod:188-203`) |
| Entitlements | 🟡 | rotas (`Application.rakumod:91-96`, `112-124`; `Entitlement.rakumod:5-15`); modelo `Entitlement` (`Model/Entitlement.rakumod:1-29`) |
| SKUs e subscriptions | 🟡 | rotas `GET /applications/{id}/skus` e `GET /skus/{id}/subscriptions` (`Application.rakumod:91-124`); **não há modelos `SKU` nem `Subscription`** |
| Soundboard | 🟡 | CRUD de guild sounds (`Guild.rakumod:72-77`, `313-325`, `515-521`, `650-656`) e default sounds (`Misc.rakumod:75-80`); **sem modelo e sem eventos** |
| Guild onboarding | 🟡 | `GET`/`PUT`/`PATCH /guilds/{id}/onboarding` (`Guild.rakumod:234-248`, `730-736`); **sem modelo de onboarding/prompt**; o `PATCH` não é a rota oficial (a oficial é `PUT`) |
| Incident actions | 🟡 | `PATCH`/`PUT /guilds/{id}/incident-actions` (`Guild.rakumod:443-449`, `706-712`); **sem modelo e sem eventos**; a rota oficial é `PUT` |
| Stage instances | ✅/🟡 | CRUD (`StageInstance.rakumod:5-19`); modelo de 7 campos (`Model/StageInstance.rakumod`); eventos (`Events.rakumod:206-214`) |
| Audit log | 🟡 | rota `GET /guilds/{id}/audit-logs` sem filtros (`Guild.rakumod:143-148`); modelos `AuditLog`/`AuditLogEntry`/`AuditLogChange` (`Model/AuditLog*.rakumod`), mas `changes` fica como `Positional` cru (`AuditLogEntry.rakumod:8`) |
| Guild templates | 🟡 | `GET`/`POST`/`PUT`/`DELETE` (`Guild.rakumod:128-133`, `341-346`, `666-672`, `738-744`); **sem modelo**; `PATCH` com `guild-id` é suspeito (`:531-537`) |
| Lobbies (Social SDK) | 🟡 | rotas em `Misc.rakumod:12-31`, `68-80`, `118-147`; sem documentação pública no repo |
| Application emojis | 🟡 | CRUD em `Application.rakumod:13-17`, `56-70`, `142-166`; sem modelo dedicado |
| OAuth2 | 🟡 | `GET /oauth2/@me`, `GET /oauth2/applications/@me` (`Application.rakumod:98-110`); sem fluxo de autorização/troca de código |
| Guild widget / welcome screen / vanity / preview / regions | ✅ | `Guild.rakumod:250-390`, `555-570` |

---

## 6. Qualidade

### 6.1 Tipagem e modelos

- Empacotamento consistente: `META6.json` declara os 72 módulos de `lib/` e a versão `0.3.0` (`META6.json:3`, `:17-90`), e o `User-Agent` usa a mesma versão (`Client.rakumod:43`).
- 30 arquivos de modelo, 869 linhas no total; a maioria tem entre 3 e 10 campos.
- Atributos frequentemente são `Any` ou `Str`, inclusive IDs e permissões (`Member.rakumod:7-18`, `Role.rakumod:5-14`).
- `jmap` não valida tipos, não converte snowflakes e descarta `null` (`JSONTraits.rakumod:7-27`).
- Modelos parciais existem (`PartialChannel`, `PartialGuild`, `PartialMember`) mas não são usados no fluxo de produção (nenhuma referência em `lib/` fora dos próprios arquivos; há testes em `t/41-partial-models.t`).
- `Dusk::Model::User` tem `is export is export` duplicado (`Model/User.rakumod:4`), sinal de pouca revisão.

### 6.2 Testes

| Indicador | Valor | Evidência |
|---|---:|---|
| Arquivos de teste | 49 | `t/*.t` |
| Linhas de teste | 5.413 | `t/*.t` |
| Teste de endpoints | 219 subtests, só método/path | `t/02-endpoint.t:4`, `9-14` |
| Endpoints sem teste | 34 de 241 | diff entre métodos e `t/02-endpoint.t` |
| Modelos sem nenhum teste | 7 | `AuditLog`, `AuditLogEntry`, `Entitlement`, `Integration`, `Poll`, `StageInstance`, `Team` |
| Teste de eventos “faltantes” | 8 asserções para 4 eventos | `t/42-missing-events.t:6` |
| Fixtures oficiais | 62 | `t/fixtures/official`; `t/48-fixtures.t:8-16` |
| Fixtures live | 11 | `t/fixtures/live`; `t/49-live-fixtures.t:11-38` |
| CI versionado | ❌ | não há `.github/` no repositório |

O `t/02-endpoint.t` é gerado e verifica apenas que o método existe e que o path foi montado; não valida corpo, query, modelo, auth nem semântica (`t/02-endpoint.t:9-14`). Os 34 endpoints sem teste incluem o CRUD de AutoMod, scheduled events, entitlements, onboarding/incident actions e as variantes `X2` de webhooks. O `t/48` só verifica se os fixtures são JSON válido e se o manifest cobre os arquivos (`t/48-fixtures.t:8-16`). O `t/49` hidrata apenas 7 tipos de modelo (`t/49-live-fixtures.t:11-38`).

### 6.3 Fixtures

Há um pack oficial com 62 arquivos cobrindo application, audit-log, auto-moderation, channel, emoji, entitlement, guild, guild-template, invite, message, sku, soundboard, stage-instance, sticker, subscription, user, voice e webhook. O pack live tem 11 respostas sanitizadas.

O problema é que **fixtures não implicam suporte**: existem fixtures de `sku`, `subscription`, `soundboard` e `guild-template`, mas não existem modelos `SKU`, `Subscription`, `SoundboardSound` ou `GuildTemplate`. O `t/48` não tenta hidratá-los; o `t/49` também não.

### 6.4 Documentação

| Documento | Status | Evidência |
|---|---|---|
| `README.md` | 🟡 | quick start correto, mas recursos superestimados (`README.md:45-51`) e roadmap à frente do código (`:99-108`) |
| `docs/PRD.md` | 🟡 | declara todos os epics implementados (`PRD.md:3`), mas o inventário ainda encontra lacunas de cobertura |
| `docs/API_REFERENCE.md` | ❌ | vários exemplos usam APIs inexistentes: `Dispatcher.new` sem `events` (`:249`), `.on(MessageCreate, sub)` (`:252`), Voice sem `channel-id` (`:289-296`), `rate-limiter` no construtor (`:505-511`), `VerificationLevel::None` (`:414`) |
| `docs/INTERNALS.md` | 🟡 | diz que o parser nativo procura caminho relativo (`:34`), mas o default é absoluto (`Internal/Parser/Native.rakumod:7`) |
| `CHANGELOG.md` | 🟡 | fala em 219 endpoints (`:52`), o código tem 241 rotas |
| Exemplos | ❌ | `examples/04-slash-commands.raku` usa `$client.rest` (`:37`), `$client.dispatcher` (`:49`), `reply(content => ...)` (`:63-66`), `.to-hash` (`:72`) e `$client.connect()` (`:91`), todos inexistentes |
| última atualização da API reference | 🟡 | `2025-02-26` (`API_REFERENCE.md:584`), anterior ao estado atual do repo |

---

## 7. Lacunas priorizadas

### P0 — impedem um bot de produção

1. **Upload multipart/attachments ausente.** Não dá para enviar arquivos, avatares, banners, emojis ou stickers pela biblioteca; o smoke usa `curl` (`Route.rakumod:7`; `Client.rakumod:100-102`; `smoke/smoke-05-file-upload.raku:18-28`).
2. **Voz incompleta e provavelmente sem áudio audível.** Falta `OP 5 SPEAKING`, a negociação de modo é hardcoded e xchacha não está integrado (`Gateway.rakumod:13`, `143-155`; `Client.rakumod:83`).
3. **Voz sem recepção, sem decrypt e sem DAVE/E2EE.** Não há caminho de áudio de entrada nem protocolo moderno de voz (`UDP.rakumod:89-95`; `Crypto.rakumod:6-35`).
4. **Interações incompletas.** Sem autocomplete, follow-up, verificação de permissão, tipos de interação, i18n ou roteamento de componentes; os exemplos oficiais não executam (`Response.rakumod:25-66`; `Command.rakumod:52-88`; `examples/04:33-91`).
5. **Gateway sem sharding, compressão e resume confiável.** Identify sem `shard`/presence; reconnect recria conexão de dentro do handler; queda de rede encerra o Supplier (`Connection.rakumod:46`, `122-127`, `167-181`, `191-197`).
6. **REST sem query/paginação e quase sem modelos.** 236 de 241 rotas devolvem `Hash`; não há `limit/before/after` nas listagens principais (`Channel.rakumod:104-109`; `Guild.rakumod:143-148`; `Client.rakumod:143-145`).
7. **Documentação e exemplos divergem do código.** Isso aumenta o custo de adoção e esconde as lacunas acima (`docs/API_REFERENCE.md:249-258`, `:505-511`; `examples/04:37-91`).

### P1 — necessárias para paridade competitiva

8. **Cache incompleto e desconectado.** Só 4 tipos, sem membros/roles/presenças/voice states, sem update/delete e sem resync (`Cache.rakumod:29-32`, `101-129`).
9. **Forums/media e Components v2 ausentes.** `ChannelType` sem 15/16 e sem builders novos (`Enum.rakumod:17-28`; `Component.rakumod:21-28`).
10. **Modelos ausentes para SKU, subscription, soundboard, template, onboarding, incident actions e thread metadata.** As rotas existem, mas o retorno é `Hash`.
11. **Audit log sem filtros e com modelo raso.** Sem `user_id/action_type/before/after/limit`; `changes` cru (`Guild.rakumod:143-148`; `AuditLogEntry.rakumod:8`).
12. **Permissões sem calculadora e enum com problemas.** `ViewGuild` duplica `Connect` (`Enum.rakumod:66-67`), faltam flags recentes (`CreateEvents`, `UseSoundboard`, `UseExternalSounds`, `SendVoiceMessages`) e não há resolução base + overwrites (`Enum.rakumod:46-87`).
13. **Webhooks sem verificação de assinatura e sem `wait`.** `Application.verify-key` existe, mas não é usado (`Model/Application.rakumod:16`; `Webhook.rakumod:145-151`).
14. **Testes rasos e sem CI.** 34 endpoints sem teste, 7 modelos sem teste, `t/02` só valida path/método, nenhum workflow de CI (`t/02-endpoint.t:9-14`).

### P2 — qualidade e ergonomia

15. **Builder de embed, `allowed_mentions` e `X-Audit-Log-Reason` ausentes.** (`Embed.rakumod:38`; `Route.rakumod:5-8` não tem campo de headers; nenhuma referência a `allowed_mentions` no cliente).
16. **Parser nativo com caminho absoluto e escopo só `id`/`name`.** (`Internal/Parser/Native.rakumod:7`, `45-60`; `docs/INTERNALS.md:30-34`).
17. **`Cache::WarMode` e modelos parciais são código não usado no runtime.** (`Cache/WarMode.rakumod:5-6`; `PartialChannel`, `PartialGuild`, `PartialMember`).
18. **Sem cliente de alto nível/lifecycle.** O usuário monta `Rest::Client`, `Connection`, `Dispatcher` e `Cache` manualmente; não há `Dusk::Client`, `connect()`, `await-ready`, plugins/cogs.
19. **Sem observabilidade configurável.** O cliente usa `note` para imprimir o corpo de erro (`Client.rakumod:156`); não há logger, métricas ou tracing.
20. **Sem configuração de proxy/timeout/base URL no construtor.** (`Client.rakumod:18-24`, `81-89`).

---

## 8. Declarado vs implementado

| Declaração | Onde está declarado | O que o código mostra |
|---|---|---|
| “xchacha20_poly1305” como criptografia de voz | `README.md:47`, `:51` | `Client.play` usa `encrypt-frame` (xsalsa) (`Voice/Client.rakumod:83`); xchacha só existe como função isolada (`Crypto.rakumod:85-112`) |
| “proactive rate limiting” | `README.md:49`, `:70`; `docs/INTERNALS.md:42-44` | buckets proativos existem, mas o rate limit global não é integrado ao caminho real (`Client.rakumod:123-126`) |
| “219 REST endpoints” | `CHANGELOG.md:52` | 241 rotas (`Rest/Endpoint/*.rakumod`) |
| “Comprehensive endpoint mapping to typed Route objects” | `README.md:45` | 5 rotas com `target-model`; as outras devolvem `Hash` (`Channel.rakumod:93`, `Guild.rakumod:139`, `Application.rakumod:31`) |
| “Voice Support — Audio transmission, UDP connection, and encryption” | `README.md:47` | só transmissão; sem recepção, sem `SPEAKING`, sem DAVE (`Voice/UDP.rakumod:89-95`; `Voice/Gateway.rakumod:13`) |
| “todos os epics implementados” | `docs/PRD.md:3` | lacunas de cobertura acima; o próprio PRD admite que o parser nativo só preenche `id`/`name` (`PRD.md:3`) |
| `Dispatcher.new` sem argumentos | `docs/API_REFERENCE.md:249`, `:534`, `:556` | `events` é obrigatório (`Dispatcher.rakumod:25`) |
| `dispatcher.on(MessageCreate, sub ...)` | `docs/API_REFERENCE.md:252-258` | assinatura é `on(Str $event-name --> Supply)` (`Dispatcher.rakumod:28-30`) |
| Voice sem `channel-id` | `docs/API_REFERENCE.md:289-296` | `channel-id` é obrigatório (`Voice/Client.rakumod:13`) |
| `Rest::Client.new(rate-limiter => ...)` | `docs/API_REFERENCE.md:505-511` | construtor aceita apenas `token` e `api-version` (`Client.rakumod:18-24`) |
| `VerificationLevel::None` | `docs/API_REFERENCE.md:414` | o valor se chama `VerificationLevelNone` (`Enum.rakumod:90-96`) |
| `$client.rest`, `$client.dispatcher`, `$client.connect()` | `examples/04-slash-commands.raku:37`, `49`, `91` | `Dusk::Rest::Client` não tem esses membros (`Client.rakumod:10-16`, `162-171`) |
| `Response.reply(content => ...)` e `.to-hash` | `examples/04-slash-commands.raku:63-72` | `reply` é posicional e devolve `Hash` (`Response.rakumod:35-40`) |
| `body => $cmd.to-hash` no registro | `examples/04-slash-commands.raku:31-34` | o endpoint já recebe `*%body`; o payload fica aninhado (`Application.rakumod:150-156`) |
| Caminho relativo do parser nativo | `docs/INTERNALS.md:34` | default absoluto `/home/micelio/git/Dusk/ext/simdjson/libdusk_native.so` (`Native.rakumod:7`) |

---

## 9. Comparação com wrappers SOTA

Referência genérica: discord.js v14, discord.py 2.x, hikari e serenity. A comparação é por capacidade, não por API específica.

| Capacidade | Dusk hoje | Wrappers SOTA | Evidência Dusk |
|---|---|---|---|
| Cliente de alto nível/lifecycle | ❌ | `Client`/`Bot` com login, ready, close, tasks | não há `lib/Dusk/Client.rakumod`; `Connection.rakumod:69` é só Gateway |
| Sharding | ❌ | `ShardingManager`, `AutoShardedClient`, shard manager | Identify sem `shard` (`Connection.rakumod:167-181`) |
| Command framework | 🟡 builders | tree/cogs, checks, converters, cooldowns, error handlers | `Command.rakumod:52-88` |
| Autocomplete | ❌ | `app_commands.autocomplete`, option autocomplete | `Response.rakumod:30` só constante |
| Context menus | 🟡 | builders específicos sem `description` | `Command.rakumod:52-87` |
| Component routing/views | ❌ | `ui.View`, collectors, persistent custom_id | `Component.rakumod:41-123` só builders |
| Follow-up de interação | ❌ | `followup.send`, `edit_original_response` | `Webhook.rakumod:145-151` só rota crua |
| Permissões | ❌ | bitfield, resolução de overwrites, checks | `Member.rakumod:10/17`; `Enum.rakumod:46-87` |
| Upload multipart | ❌ | `AttachmentBuilder`, `File`, multipart REST | `Route.rakumod:7`; `Client.rakumod:100-102` |
| Paginação | ❌ | iteradores/`fetch_many` | `Channel.rakumod:104-109` |
| Rate limit por bucket + global | 🟡 | bucket + global + retry/backoff | `RateLimiter.rakumod:84-90`; `Client.rakumod:123-126` |
| Cache completo | 🟡 | guilds, channels, members, roles, presences, voice, messages | `Cache.rakumod:29-32` |
| Voz: enviar | 🟡 | envio + speaking + negociação de modo | `Client.rakumod:70-97`; `Gateway.rakumod:143-155` |
| Voz: receber | ❌ | receive streams, decrypt, sinks | `UDP.rakumod:89-95` |
| DAVE/E2EE | ❌ | suporte ao protocolo de voz atual | `Crypto.rakumod:6-35` |
| Webhook signature | ❌ | `verifyKey`/`verify_key` | `Application.rakumod:16` só campo |
| i18n/localização | ❌ | localizations em comandos e respostas | `Interaction.rakumod:18-19` só campos |
| Modelos tipados completos | 🟡 | objetos completos por entidade | `Guild.rakumod:6-12`; `Message.rakumod:5-17` |
| Testes/CI | 🟡 | suíte + CI + contract tests | 49 arquivos; sem `.github/` |

---

## 10. Limitações desta análise

- A análise é **estática**. Nenhum teste foi executado, conforme a instrução de não rodar testes com token. Portanto, não afirmo que a suíte passa ou falha; apenas descrevo o que o código e os testes cobrem.
- Contagens de métodos e eventos foram feitas por `grep`/`awk`; nomes com sufixo `X2`/`X3` foram contados como métodos distintos, embora representem rotas duplicadas.
- A lista de eventos e rotas oficiais do Discord v10 vem de conhecimento da API, sem chamada ao vivo. Pode haver eventos novos posteriores ao corte de conhecimento.
- “SOTA” é usado como referência de capacidade, não como auditoria de versão específica de discord.js/discord.py/hikari/serenity.
- Não foram avaliados desempenho, consumo de memória, segurança de token em runtime nem comportamento em produção.

---

## Apêndice: números do repositório

| Item | Valor |
|---|---:|
| Módulos em `lib/` | 72 |
| Linhas em `lib/` | 5.557 |
| Linhas em `Rest/Endpoint/` | 1.806 |
| Métodos REST | 242 declarações (241 rotas + helper) |
| Linhas em `Model/` | 869 |
| Arquivos de modelo | 30 |
| Linhas em `Gateway/` | 468 |
| Linhas em `Voice/` | 639 |
| Linhas em `Interaction/` + `Component` | 277 |
| Linhas em `Cache/` | 268 |
| Arquivos de teste | 49 |
| Linhas de teste | 5.413 |
| Fixtures oficiais | 62 |
| Fixtures live | 11 |
| Classes de evento | 54 |
| Métodos `on-*` no Dispatcher | 46 |
| Intents | 20 |
