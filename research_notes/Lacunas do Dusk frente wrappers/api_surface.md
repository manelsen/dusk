# Superfície da API Discord v10 e recursos essenciais para um wrapper em 2026

> Snapshot usado: repositório oficial `discord/discord-api-docs`, commit de 25/11/2026 (`62ab2d5`), com o changelog indo até 23/11/2026 — [commit](https://github.com/discord/discord-api-docs/commit/62ab2d5019782add4231a3fc6ee6c0fa2d8d62d1); [Change Log](https://discord.com/developers/change-log).

## 1. Qual é a superfície atual da API v10 e o que um wrapper moderno precisa cobrir

### Takeaway
A v10 é a versão mais nova disponível da API REST, mas **não é a versão default**: omitir o número da versão na URL ainda roteia para a v6. Um wrapper de 2026 precisa fixar `/v10`, cobrir REST + Gateway + Voice Gateway + Webhooks de saída + componentes/interações, e tratar como superfície de primeira classe os recursos que amadureceram entre 2024 e 2026: user apps, Components V2, monetização, lobby, soundboard, busca de mensagens e as mudanças de privacidade/obfuscação de canais.

### Cited Findings

**Versão e transporte**
- A tabela oficial lista v10 e v9 como “Available”, v8/v7/v6 como “Deprecated” e v6 como **default**; v5 e anteriores estão descontinuadas — [API Reference — API Versioning](https://discord.com/developers/reference#api-versioning-api-versions).
- A v10 foi publicada em 14/02/2022 e introduziu, entre outras mudanças, a exigência do intent `MESSAGE_CONTENT` para conteúdo de mensagens e o header `X-Audit-Log-Reason` para ações administrativas — [Change Log — API v10](https://discord.com/developers/change-log#api-v10).
- A base URL é `https://discord.com/api` e a versão vai no caminho (`/v{version}`) — [API Reference](https://discord.com/developers/reference).
- Autenticação de bot usa `Authorization: Bot <token>`; OAuth2 usa `Authorization: Bearer <token>` — [API Reference — Authentication](https://discord.com/developers/reference#authentication).
- IDs são snowflakes de até 64 bits e são serializados como **strings** na API HTTP — [API Reference — Snowflakes](https://discord.com/developers/reference#snowflakes).
- Rate limit é por rota e global; os headers `X-RateLimit-Limit/Remaining/Reset/Reset-After/Bucket/Scope` identificam o balde, e o corpo 429 traz `retry_after` — [Rate Limits](https://discord.com/developers/topics/rate-limits).
- Requisições inválidas (401/403/429) também têm limite: 10.000 por 10 minutos por IP, com bloqueio temporário — [Rate Limits — Invalid Request Limit](https://discord.com/developers/topics/rate-limits#invalid-request-limit-aka-cloudflare-bans).
- Upload padrão passou de 10 MiB para **20 MiB** para usuários, bots, webhooks e respostas de interação em 03/09/2026 — [Change Log — Default File Upload Limit Increase](https://discord.com/developers/change-log#default-file-upload-limit-increase).

**Catálogo de recursos REST documentados** (critério de maturidade: “básico” = consolidado antes de 2024; “novo/recente” = 2024–2026; “consolidado” = sem data de introdução no changelog consultado)
| Recurso | Cobre | Maturidade |
|---|---|---|
| [Application](https://discord.com/developers/resources/application) | app, bot, instalação, contexts, role connections | básico; contexts/user apps são 2024 |
| [Application Identity Profile](https://discord.com/developers/resources/application-identity-profile) | perfis de estatísticas de jogo / widgets | novo (Social SDK) |
| [Application Role Connection Metadata](https://discord.com/developers/resources/application-role-connection-metadata) | metadados de “linked roles” | consolidado |
| [Audit Log](https://discord.com/developers/resources/audit-log) | entradas administrativas | básico desde 2017 |
| [Auto Moderation](https://discord.com/developers/resources/auto-moderation) | regras e execuções | desde 2022 |
| [Channel](https://discord.com/developers/resources/channel) | canais, threads, permissões, voz | básico |
| [Emoji](https://discord.com/developers/resources/emoji) | emojis de guild | básico |
| [Entitlement](https://discord.com/developers/resources/entitlement) | acesso premium | 2023/2024 |
| [Guild](https://discord.com/developers/resources/guild) | servidor, membros, roles, onboarding, incidentes | básico |
| [Guild Scheduled Event](https://discord.com/developers/resources/guild-scheduled-event) | eventos agendados | desde 2021 |
| [Guild Template](https://discord.com/developers/resources/guild-template) | snapshot de servidor | consolidado |
| [Invite](https://discord.com/developers/resources/invite) | convites e target users | básico; community invites 2026 |
| [Lobby](https://discord.com/developers/resources/lobby) | matchmaking / Social SDK | novo (HTTP público em 2026) |
| [Message](https://discord.com/developers/resources/message) | mensagens, anexos, embeds, componentes, busca | básico |
| [Poll](https://discord.com/developers/resources/poll) | enquetes | recente, já estável |
| [SKU](https://discord.com/developers/resources/sku) | ofertas premium | 2023/2024 |
| [Soundboard](https://discord.com/developers/resources/soundboard) | sons de voz | 2024 |
| [Stage Instance](https://discord.com/developers/resources/stage-instance) | stages ao vivo | consolidado |
| [Sticker](https://discord.com/developers/resources/sticker) | stickers | básico |
| [Subscription](https://discord.com/developers/resources/subscription) | assinaturas recorrentes | 2024 |
| [User](https://discord.com/developers/resources/user) | usuário, DMs, guilds do usuário | básico |
| [Voice](https://discord.com/developers/resources/voice) | voice states e regiões | básico; endpoints novos em 2024 |
| [Webhook](https://discord.com/developers/resources/webhook) | webhooks de entrada/saída | básico; webhook events 2024 |

**Camadas transversais que todo wrapper precisa**
- Permissões são um bitfield de 64 bits com overwrites por canal, permissões implícitas e hierarquia de roles; a doc separa permissões de guild e de canal — [Permissions](https://discord.com/developers/topics/permissions).
- OAuth2 cobre bot vs. user, escopos, PKCE e tokens; user apps usam escopos como `applications.commands` — [OAuth2](https://discord.com/developers/topics/oauth2).
- Paginação é por `before`/`after`/`around` ou `limit`, com limites variando por endpoint; mensagens e membros usam snowflakes como cursor — [API Reference — Snowflake IDs in Pagination](https://discord.com/developers/reference#snowflake-ids-in-pagination).
- Ações administrativas aceitam `X-Audit-Log-Reason` (URL-encoded, até 512 caracteres) — [Audit Log](https://discord.com/developers/resources/audit-log).
- CDN, attachment URLs assinadas e proxy de mídia fazem parte do contrato de anexos — [API Reference — Image Formatting](https://discord.com/developers/reference#image-formatting); [Signed Attachment CDN URLs](https://discord.com/developers/reference#signed-attachment-cdn-urls).
- O wrapper precisa lidar com `multipart/form-data` para uploads e com o formato de `files[n]` + `attachments` — [API Reference — Uploading Files](https://discord.com/developers/reference#uploading-files).

**Mudanças de 2026 que afetam a superfície**
- Endpoints para calcular permissões de membro/role em guild e canal, sem reimplementar a lógica: `GET /guilds/{id}/member-permissions`, `role-permissions`, e equivalentes de canal (30/10/2026) — [Change Log — New Endpoints for getting member and role permissions](https://discord.com/developers/change-log#new-endpoints-for-getting-member-and-role-permissions-for-guilds-and-channels).
- Obfuscação de canais para bots sem `VIEW_CHANNEL`: no Gateway o canal chega com `name = "___hidden___"`, flag `CHANNEL_OBFUSCATED` (`1 << 17`) e overwrite negando `VIEW_CHANNEL`; no HTTP, `GET /guilds/{id}/channels` omite o canal (16/11/2026) — [Change Log — Channel Obfuscation is Now Live for All Bots](https://discord.com/developers/change-log#channel-obfuscation-is-now-live-for-all-bots).
- Busca de mensagens em guild por conteúdo, autor, canal, menções, anexos e embeds, exigindo `READ_MESSAGE_HISTORY` + `MESSAGE_CONTENT` (19/03/2026) — [Change Log — Search Guild Messages Endpoint](https://discord.com/developers/change-log#search-guild-messages-endpoint).
- Convites com `role_ids` e lista de usuários-alvo, depois endpoints para adicionar/remover alvos individualmente (13/01/2026 e 18/09/2026) — [Change Log — New Invite Endpoints](https://discord.com/developers/change-log#new-invite-endpoints); [New Invite Target User Endpoints](https://discord.com/developers/change-log#new-invite-target-user-endpoints-and-options).
- Age assurance global (22/09/2026) não muda a API, mas altera comportamento observável: custom status pode sumir de presences, Activities podem exigir faixa etária, limites de gastos parentais e filtragem de DMs — [Change Log — Age Assurance](https://discord.com/developers/change-log#age-assurance-what-it-means-for-discord-developers).

### Inferences
- Fixar `v10` é obrigatório; confiar no default é um bug latente, porque o default documentado é v6.
- Um wrapper “moderno” não pode ser só REST: precisa de Gateway, Voice Gateway e receptor de webhook events, porque várias capacidades (entitlements, lobby messages, application authorized) só chegam por webhook.
- A superfície de 2026 é grande o suficiente para justificar módulos separados: REST, Gateway, Voice, Interações/Componentes, Monetização, Webhooks de saída.
- O tratamento de canal obfuscado e de `app_permissions` em interações são requisitos de correção, não features opcionais: um cache ingênuo passa a vazar metadados ou a negar permissões erradas.

### Gaps
- A documentação não publica um número fixo para o rate limit global; só descreve headers e comportamento. Não há valor oficial para citar.
- Não há uma página única “índice de recursos”; o catálogo acima foi montado a partir do diretório `developers/resources` do repositório oficial e dos links individuais.
- A v11 é mencionada em notas de mudanças futuras (ex.: paginação de thread members), mas não aparece como versão disponível na tabela oficial; não há data de lançamento.

## 2. Quais recursos de interação existem hoje

### Takeaway
O núcleo de interações é antigo e estável — slash commands (2020), botões/selects (2021), context menus (2021), autocomplete (2021), modais (2022) —, mas 2024–2026 adicionaram três camadas que um wrapper moderno precisa modelar: **user apps** com contexts/installation types, **Components V2** com layout composable, e **modais ricos** (file upload, radio, checkbox). Premium buttons e entry point commands completam o catálogo de monetização/Activities.

### Cited Findings

**Comandos e contextos**
- Tipos de comando: `CHAT_INPUT` (1), `USER` (2), `MESSAGE` (3) e `PRIMARY_ENTRY_POINT` (4) — [Application Commands — Command Types](https://discord.com/developers/interactions/application-commands#application-command-object-application-command-types).
- Limites atuais: 100 comandos globais `CHAT_INPUT`, 15 `USER`, 15 `MESSAGE`, 1 `PRIMARY_ENTRY_POINT`; os mesmos limites valem por guild, exceto entry point — [Application Commands](https://discord.com/developers/interactions/application-commands).
- Cada comando aceita até 25 opções; cada opção com choices aceita até 25 choices; `autocomplete` não pode coexistir com `choices` — [Application Command Option Structure](https://discord.com/developers/interactions/application-commands#application-command-object-application-command-option-structure).
- Opções suportam `STRING`, `INTEGER`, `BOOLEAN`, `USER`, `CHANNEL`, `ROLE`, `MENTIONABLE`, `NUMBER`, `ATTACHMENT`; `ATTACHMENT` ganhou filtro `file_types` (image/video/audio/extensão, máx. 10) em 05/08/2026 — [Change Log — Filter File Types in File Uploads and Attachment Options](https://discord.com/developers/change-log#filter-file-types-in-file-uploads-and-attachment-options).
- Comandos podem ser globais ou por guild; globais têm read-repair e demora de propagação, guild commands atualizam na hora — [Application Commands — Registering a Command](https://discord.com/developers/interactions/application-commands#registering-a-command).
- `contexts` define onde o comando aparece: `GUILD` (0), `BOT_DM` (1) e `PRIVATE_CHANNEL` (2, só para user-installed apps); `integration_types` define `GUILD_INSTALL` (0) e `USER_INSTALL` (1) — [Application Commands — Contexts](https://discord.com/developers/interactions/application-commands#contexts); [Interaction Context Types](https://discord.com/developers/interactions/receiving-and-responding#interaction-object-interaction-context-types).
- `default_member_permissions`, permissões por comando e sincronização em massa são parte do modelo de autorização — [Application Commands — Permissions](https://discord.com/developers/interactions/application-commands#permissions).
- Comandos suportam localização de nome/descrição/opções e `nsfw` para age-restriction — [Application Commands — Localization](https://discord.com/developers/interactions/application-commands#localization); [Age-Restricted Commands](https://discord.com/developers/interactions/application-commands#age-restricted-commands).
- Subcommands e subcommand groups aninham opções e aparecem no payload como `subcommand`/`subcommand_group` — [Application Commands — Subcommands](https://discord.com/developers/interactions/application-commands#subcommands-and-subcommand-groups).
- `PRIMARY_ENTRY_POINT` é o comando que abre uma Activity no App Launcher; quando Activities são habilitadas, um comando “Launch” é criado automaticamente — [Application Commands — Entry Point Commands](https://discord.com/developers/interactions/application-commands#entry-point-commands).

**Respostas**
- Tipos de resposta: `PONG` (1), `CHANNEL_MESSAGE_WITH_SOURCE` (4), `DEFERRED_CHANNEL_MESSAGE_WITH_SOURCE` (5), `DEFERRED_UPDATE_MESSAGE` (6), `UPDATE_MESSAGE` (7), `APPLICATION_COMMAND_AUTOCOMPLETE_RESULT` (8), `MODAL` (9), `PREMIUM_REQUIRED` (10, **deprecated**), `LAUNCH_ACTIVITY` (12) — [Interaction Callback](https://discord.com/developers/interactions/receiving-and-responding#interaction-callback).
- Respostas podem ser efêmeras, e há endpoints de follow-up, edição e deleção da resposta original — [Followup Messages](https://discord.com/developers/interactions/receiving-and-responding#followup-messages).
- User-installed apps têm limite de **5 follow-ups** por interação; apps instalados em guild não têm esse limite — [Change Log — User-Installed Apps GA](https://discord.com/developers/change-log#user-installed-apps-general-availability).
- `authorizing_integration_owners` distingue quem autorizou o app (usuário ou guild) do usuário que disparou a interação; `context` informa a superfície — [Interaction Object](https://discord.com/developers/interactions/receiving-and-responding#interaction-object).
- `entitlements` vêm no payload da interação para apps monetizados — [Interaction Object](https://discord.com/developers/interactions/receiving-and-responding#interaction-object); [Monetization — Entitlements on Interaction Payloads](https://discord.com/developers/monetization/implementing-app-subscriptions#accessing-entitlements-on-interaction-payloads).

**Componentes**
- Componentes atuais (tipo → uso): Action Row (1), Button (2), String Select (3), Text Input (4), User/Role/Mentionable/Channel Select (5–8), Section (9), Text Display (10), Thumbnail (11), Media Gallery (12), File (13), Separator (14), Container (17), Label (18), File Upload (19), Radio Group (21), Checkbox Group (22), Checkbox (23) — [Component Types](https://discord.com/developers/components/reference#component-object-component-types).
- Components V2 é ativado pelo flag de mensagem `IS_COMPONENTS_V2` (`1 << 15`); com ele, a mensagem só pode conter `components` — enviar `content`, `embeds`, `sticker_ids`, `poll` ou `shared_client_theme` retorna 400 — [Message Flags](https://discord.com/developers/resources/message#message-object-message-flags); [Components Overview](https://discord.com/developers/components/overview).
- Components V2 foi anunciado em 22/04/2025 com Section, Container, Separator, Text Display, Thumbnail, Media Gallery e File; limites iniciais de 10 top-level e 30 total — [Change Log — Introducing New Components for Messages](https://discord.com/developers/change-log#introducing-new-components-for-messages).
- Em 29/04/2025 os limites subiram para **40 componentes totais**, sem limite de top-level e sem limite de componentes dentro de Container; mensagens legadas continuam com 5 action rows — [Change Log — Raised Component Limits](https://discord.com/developers/change-log#raised-component-limits).
- Text Display aceita até 4.000 caracteres — [Text Display](https://discord.com/developers/components/reference#text-display).
- Botões têm 6 estilos: Primary (1), Secondary (2), Success (3), Danger (4), Link (5) e Premium (6) — [Button Styles](https://discord.com/developers/components/reference#button-button-styles).
- Link buttons exigem `url` (máx. 512), não podem ter `custom_id` e **não enviam interação** — [Button Structure](https://discord.com/developers/components/reference#button-button-structure).
- Premium buttons exigem `sku_id`, não podem ter `custom_id`, `label`, `url` nem `emoji`, e **não enviam interação**; foram introduzidos em 17/06/2024 e substituem o response type `PREMIUM_REQUIRED` — [Change Log — Premium Apps: New Premium Button Style](https://discord.com/developers/change-log#premium-apps-new-premium-button-style-deep-linking-url-schemes).
- Botões e selects com `custom_id` geram `MESSAGE_COMPONENT`; selects existem desde 30/06/2021 e botões desde 26/05/2021 — [Change Log — Buttons and Message Components](https://discord.com/developers/change-log#buttons-and-message-components); [Change Log — Select Menu Components](https://discord.com/developers/change-log#select-menu-components).
- Modais são abertos com response type 9, têm `custom_id` e `title` (máx. 45), e o submit gera `MODAL_SUBMIT` — [Interaction Response — Modal](https://discord.com/developers/interactions/receiving-and-responding#interaction-response-object-modal); [Interaction Type](https://discord.com/developers/interactions/receiving-and-responding#interaction-object-interaction-type).
- Modais ganharam componentes novos em três ondas: 25/08/2025, 10/09/2025 e 15/10/2025 (File Upload); em 12/02/2026 chegaram Radio Group, Checkbox Group e Checkbox — [Change Log — New Modal Components](https://discord.com/developers/change-log#new-modal-components); [More Modal Components](https://discord.com/developers/change-log#more-modal-components); [File Upload Component in Modals](https://discord.com/developers/change-log#file-upload-component-in-modals); [Radio Groups, Checkbox Groups, and Checkboxes in Modals](https://discord.com/developers/change-log#radio-groups-checkbox-groups-and-checkboxes-in-modals).
- Autocomplete foi introduzido em 27/10/2021; fuzzy search no cliente chegou em 11/09/2026, mas a API continua recebendo `focused` e devolvendo choices — [Change Log — Application Command Autocomplete Interactions](https://discord.com/developers/change-log#application-command-autocomplete-interactions); [Change Log — Slash Command Improvements](https://discord.com/developers/change-log#slash-command-improvements-and-mobile-fixes).
- Context menus (`USER`/`MESSAGE`) existem desde 10/08/2021; em 03/03/2026 o limite subiu de 5 para **15 por tipo** — [Change Log — User and Message Commands](https://discord.com/developers/change-log#user-and-message-commands); [Change Log — Updates to Context Menu Commands](https://discord.com/developers/change-log#updates-to-context-menu-commands).
- User apps ficaram em beta em 18/03/2024 e GA em 27/06/2024; podem ser instalados no usuário, aparecem em DMs/GDMs e respeitam as permissões do usuário na superfície — [Change Log — User-Installable Apps Preview](https://discord.com/developers/change-log#userinstallable-apps-preview); [User-Installed Apps GA](https://discord.com/developers/change-log#user-installed-apps-general-availability); [Application — Installation Context](https://discord.com/developers/resources/application#installation-context).
- `app_permissions` em interações agora resolve a permissão efetiva do canal (16/07/2026) — [Change Log — Resolved Channel app_permissions in Interactions](https://discord.com/developers/change-log#resolved-channel-app-permissions-in-interactions).

### Inferences
- Um wrapper completo precisa de um modelo unificado de “componente” que sirva para mensagem e modal, com builders separados para layout (V2) e input (modal), e validação de limites por contexto.
- User apps obrigam o wrapper a carregar `integration_types`, `contexts`, `authorizing_integration_owners` e `app_permissions` no modelo de interação; tratar tudo como “guild command” quebra os casos de DM/GDM.
- Premium e link buttons são casos especiais que não geram evento; o wrapper não deve registrá-los em um collector de componentes.
- A distinção entre “comando global” e “comando de guild” precisa ser explícita na API do wrapper, porque os tempos de propagação e os limites são diferentes.
- Componentes V2 não substituem o sistema legado: a doc diz que o comportamento legado não será depreciado. O wrapper precisa suportar os dois, message-by-message.

### Gaps
- A doc não fixa um limite explícito de componentes por modal na página consultada; o limite prático pode variar por tipo e não foi confirmado.
- Não encontrei data oficial de introdução de “age-restricted commands” no changelog; o campo `nsfw` está documentado, mas sem marco temporal.
- Não há indicação de que o response type `PREMIUM_REQUIRED` será removido; ele está marcado como deprecated, mas ainda documentado.

## 3. Quais recursos de guild/servidor existem

### Takeaway
Guild é a maior área da API e a mais “antiga”: canais, threads, fóruns, eventos, stages, onboarding, audit log, automod, templates, integrações, webhooks e convites já existem há anos. O que mudou em 2025–2026 foi sobretudo **governança e privacidade**: incident actions, invites com alvos/roles, busca de mensagens, endpoints de permissão e obfuscação de canais. Um wrapper moderno precisa cobrir o núcleo antigo e também essas adições de 2026.

### Cited Findings

**Canais, threads e fóruns**
- Tipos de canal incluem `GUILD_TEXT` (0), `GUILD_VOICE` (2), `GUILD_ANNOUNCEMENT` (5), `GUILD_STAGE_VOICE` (13), `GUILD_FORUM` (15) e `GUILD_MEDIA` (16) — [Channel Types](https://discord.com/developers/resources/channel#channel-object-channel-types).
- `GUILD_FORUM` e `GUILD_MEDIA` só contêm threads; têm `available_tags` (até 20), `applied_tags` (até 5), `default_reaction_emoji`, `default_sort_order`, `default_forum_layout` e flag `REQUIRE_TAG` — [Channel Object](https://discord.com/developers/resources/channel#channel-object); [Forum Tag Object](https://discord.com/developers/resources/channel#forum-tag-object).
- Fóruns foram lançados em 2022 (abril e setembro no changelog); `GUILD_MEDIA` chegou em 01/08/2023 e a doc ainda avisa que está em desenvolvimento ativo — [Change Log — Forum Channels Release](https://discord.com/developers/change-log#forum-channels-release); [Change Log — New GUILD_MEDIA channel type](https://discord.com/developers/change-log#new-guild_media-channel-type); [Channel Types](https://discord.com/developers/resources/channel#channel-object-channel-types).
- Threads têm tipos `ANNOUNCEMENT_THREAD` (10), `PUBLIC_THREAD` (11) e `PRIVATE_THREAD` (12), com metadata de archive, `locked`, `pinned`, `invitable` e membros paginados — [Thread Metadata Object](https://discord.com/developers/resources/channel#thread-metadata-object); [Thread Member Object](https://discord.com/developers/resources/channel#thread-member-object).
- É possível criar thread a partir de mensagem, sem mensagem, ou dentro de fórum/media; fóruns exigem `thread_name`/`applied_tags` no webhook e no create — [Start Thread from Message](https://discord.com/developers/resources/channel#start-thread-from-message); [Start Thread in Forum or Media Channel](https://discord.com/developers/resources/channel#start-thread-in-forum-or-media-channel).
- `THREAD_LIST_SYNC`, `THREAD_CREATE/UPDATE/DELETE` e `THREAD_MEMBERS_UPDATE` vêm no intent `GUILDS`; `THREAD_MEMBERS_UPDATE` só traz outros usuários se `GUILD_MEMBERS` estiver habilitado — [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents); [Caveats](https://discord.com/developers/events/gateway#caveats).
- O tópico `topics/threads` documenta arquivamento, limites e permissões de threads — [Threads](https://discord.com/developers/topics/threads).

**Eventos e stages**
- Guild scheduled events têm `entity_type` `STAGE_INSTANCE` (1), `VOICE` (2) e `EXTERNAL` (3), status `SCHEDULED/ACTIVE/COMPLETED/CANCELED`, `user_count`, imagem e `recurrence_rule` — [Guild Scheduled Event Object](https://discord.com/developers/resources/guild-scheduled-event#guild-scheduled-event-object).
- Eventos externos exigem `entity_metadata.location` e `scheduled_end_time`; eventos de stage/voice exigem `channel_id` — [Field Requirements by Entity Type](https://discord.com/developers/resources/guild-scheduled-event#guild-scheduled-event-object-field-requirements-by-entity-type).
- Scheduled events foram introduzidos em 23/11/2021 e têm intent próprio `GUILD_SCHEDULED_EVENTS` (`1 << 16`) — [Change Log — Guild Scheduled Events](https://discord.com/developers/change-log#guild-scheduled-events); [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents).
- Stage instance representa um stage “ao vivo”; tem `topic`, `privacy_level` (só `GUILD_ONLY` na prática), `guild_scheduled_event_id` e auto-close quando não há speakers — [Stage Instance](https://discord.com/developers/resources/stage-instance).
- Stage channels usam `GUILD_STAGE_VOICE`; speakers são voice states sem `suppress` e sem `request_to_speak_timestamp`; moderadores precisam de `MANAGE_CHANNELS`, `MUTE_MEMBERS` e `MOVE_MEMBERS` — [Stage Instance — Definitions](https://discord.com/developers/resources/stage-instance#definitions).
- Stage instances não têm data de introdução no changelog consultado; são um recurso consolidado (o exemplo da doc usa IDs de 2020/2021) — [Stage Instance](https://discord.com/developers/resources/stage-instance).

**Onboarding, welcome e screening**
- Guild onboarding tem `prompts`, `default_channel_ids`, `enabled` e `mode` (`ONBOARDING_DEFAULT` 0 / `ONBOARDING_ADVANCED` 1); prompts têm opções com canais/roles, `single_select`, `required`, `in_onboarding` — [Guild Onboarding Object](https://discord.com/developers/resources/guild#guild-onboarding-object).
- Endpoints: `GET/PUT /guilds/{id}/onboarding`; para habilitar, a guild precisa de pelo menos 7 default channels, e 5 deles precisam permitir envio para `@everyone` — [Get Guild Onboarding](https://discord.com/developers/resources/guild#get-guild-onboarding).
- Welcome screen e membership screening são objetos/endpoints separados (`GET/PATCH /guilds/{id}/welcome-screen`) — [Welcome Screen Object](https://discord.com/developers/resources/guild#welcome-screen-object); [Membership Screening Object](https://discord.com/developers/resources/guild#membership-screening-object).
- Não há entrada de changelog para onboarding na janela 2024–2026; é um recurso consolidado, mas a data original não está documentada nessa fonte.

**Incidentes e moderação**
- `incidents_data` no guild traz `invites_disabled_until`, `dms_disabled_until`, `dm_spam_detected_at` e `raid_detected_at` — [Incidents Data Object](https://discord.com/developers/resources/guild#incidents-data-object).
- `PUT /guilds/{id}/incident-actions` permite desabilitar convites e DMs por até 24 horas; exige `MANAGE_GUILD` e retorna o objeto de incidentes — [Modify Guild Incident Actions](https://discord.com/developers/resources/guild#modify-guild-incident-actions).
- Auto moderation tem triggers `KEYWORD` (1), `SPAM` (3), `KEYWORD_PRESET` (4), `MENTION_SPAM` (5) e `MEMBER_PROFILE` (6) — [Trigger Types](https://discord.com/developers/resources/auto-moderation#auto-moderation-rule-object-trigger-types).
- Ações: `BLOCK_MESSAGE` (1), `SEND_ALERT_MESSAGE` (2), `TIMEOUT` (3) e `BLOCK_MEMBER_INTERACTION` (4); timeout máximo de 4 semanas — [Action Types](https://discord.com/developers/resources/auto-moderation#auto-moderation-rule-object-action-types).
- Auto moderation chegou em 16/06/2022; `MEMBER_PROFILE` é de 31/05/2024; os intents são `AUTO_MODERATION_CONFIGURATION` (`1 << 20`) e `AUTO_MODERATION_EXECUTION` (`1 << 21`) — [Change Log — Auto Moderation](https://discord.com/developers/change-log#auto-moderation); [Change Log — Auto Moderation Member Profile Rule](https://discord.com/developers/change-log#auto-moderation-member-profile-rule); [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents).
- Audit log guarda entradas por **45 dias**, expõe `GET /guilds/{id}/audit-logs` e dispara `GUILD_AUDIT_LOG_ENTRY_CREATE`; ações aceitam `X-Audit-Log-Reason` — [Audit Logs](https://discord.com/developers/resources/audit-log).
- Audit logs existem desde 24/07/2017; em 29/10/2026 ganharam `CHANNEL_POSITION_UPDATE` (16) e `ROLE_POSITION_UPDATE` (33), além de documentação de “entry merging” — [Change Log — Channel and Role Position Update Audit Logs](https://discord.com/developers/change-log#channel-and-role-position-update-audit-logs).

**Templates, integrações, webhooks e convites**
- Guild template é um código que cria uma guild a partir de um snapshot; tem `serialized_source_guild`, `usage_count`, `is_dirty`, e endpoints Get/Create/Sync/Modify/Delete — [Guild Template](https://discord.com/developers/resources/guild-template).
- Criar guild por app foi **descontinuado em 15/07/2025**; o endpoint `POST /guilds` não está mais disponível para aplicações — [Change Log — Deprecating Guild Creation by Apps](https://discord.com/developers/change-log#deprecating-guild-creation-by-apps).
- Integrations têm tipos `twitch`, `youtube`, `discord` e `guild_subscription`; o objeto inclui `account`, `synced_at`, `subscriber_count`, `scopes` e `application` — [Integration Object](https://discord.com/developers/resources/guild#integration-object).
- Endpoints de integração são `GET /guilds/{id}/integrations` e `DELETE /guilds/{id}/integrations/{id}`; eventos vêm no intent `GUILD_INTEGRATIONS` (`1 << 4`) — [Get Guild Integrations](https://discord.com/developers/resources/guild#get-guild-integrations); [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents).
- Webhooks têm tipos Incoming (1), Channel Follower (2) e Application (3); `Execute Webhook` aceita `content`, `embeds`, `components`, `files`, `poll`, `thread_name`, `applied_tags` e `wait` — [Webhook Types](https://discord.com/developers/resources/webhook#webhook-object-webhook-types); [Execute Webhook](https://discord.com/developers/resources/webhook#execute-webhook).
- `with_components=true` permite que webhooks usem componentes; webhooks de aplicação podem usar todos, webhooks de terceiros só componentes não interativos — [Execute Webhook — Query Params](https://discord.com/developers/resources/webhook#execute-webhook-query-string-params).
- Webhook Events (webhooks de saída) foram lançados em 25/10/2024 e entregam `APPLICATION_AUTHORIZED`, `APPLICATION_DEAUTHORIZED`, `ENTITLEMENT_CREATE/UPDATE/DELETE`, `QUEST_USER_ENROLLMENT` (indisponível), `LOBBY_MESSAGE_*` e `GAME_DIRECT_MESSAGE_*` — [Change Log — Webhook Events](https://discord.com/developers/change-log#webhook-events); [Webhook Events — Event Types](https://discord.com/developers/events/webhook-events#event-types).
- Convites têm tipos `GUILD` (0), `GROUP_DM` (1) e `FRIEND` (2), target types `STREAM` (1) e `EMBEDDED_APPLICATION` (2), contagens aproximadas e `roles` — [Invite Object](https://discord.com/developers/resources/invite#invite-object).
- Convites com `target_users_file` (CSV) e `role_ids` chegaram em 13/01/2026; em 18/09/2026 vieram `target_user_ids`, Add/Remove/Bulk Add/Bulk Delete Target User — [Change Log — New Invite Endpoints](https://discord.com/developers/change-log#new-invite-endpoints); [New Invite Target User Endpoints](https://discord.com/developers/change-log#new-invite-target-user-endpoints-and-options).
- Community invites sofreram mudanças de segurança em 05/02/2026 (CSV padronizado e role parcial em `GET /channels/{id}/invites`) — [Change Log — Community Invites Update](https://discord.com/developers/change-log#community-invites-update).

**Núcleo de guild**
- Guild CRUD, membros, roles, bans (com paginação), prune, widgets, vanity URL, voice regions e welcome screen estão todos em `resources/guild` — [Guild Resource](https://discord.com/developers/resources/guild).
- `GET /guilds/{id}/channels` omite canais que o bot não pode ver desde 16/11/2026; o Gateway ainda os envia obfuscados — [Change Log — Channel Obfuscation](https://discord.com/developers/change-log#channel-obfuscation-is-now-live-for-all-bots).

### Inferences
- Um wrapper moderno precisa separar “guild cache” de “canal visível”: a obfuscação de 2026 quebra a suposição de que todo canal do `GUILD_CREATE` é legível.
- Fóruns e threads exigem modelos próprios (tags, layout, sort, arquivamento, membros), não apenas “canal com mensagens”.
- Onboarding e incident actions são operações de alto nível que normalmente ficam fora dos wrappers pequenos; para paridade com discord.js/discord.py, precisam existir.
- Templates perderam parte do valor para bots depois da remoção de criação de guild por app; o wrapper ainda deve gerenciá-los, mas não pode prometer “criar servidor”.
- Webhook events são a única forma de receber `APPLICATION_AUTHORIZED` e `LOBBY_MESSAGE_*`; um wrapper que só faz Gateway fica incompleto para user apps, monetização e lobby.

### Gaps
- Não há data oficial de introdução de onboarding, stage instances e guild templates no changelog consultado; usei “consolidado” em vez de afirmar um ano.
- A doc não lista um limite global de canais/threads por guild; os limites são por campo (tags, applied_tags) e por endpoint.
- Integrations de `guild_subscription` são legadas e pouco documentadas; não há fluxo completo de criação documentado para apps.
- Não encontrei confirmação oficial de que `GUILD_MEDIA` saiu de “active development”; a doc ainda traz o aviso.

## 4. Quais recursos de monetização e novidades existem

### Takeaway
Monetização é hoje um subsistema completo: SKUs (durable, consumable, subscription), entitlements, subscriptions de usuário e de guild, premium buttons, compras únicas e store. Em paralelo, 2024–2026 trouxeram soundboard, lobby, Activities/entry point, polls e mudanças de age assurance. Um wrapper moderno precisa tratar entitlements como fonte de verdade de acesso e expor eventos de ciclo de vida de subscription.

### Cited Findings

**SKUs, entitlements e subscriptions**
- SKU types: `DURABLE` (2), `CONSUMABLE` (3), `SUBSCRIPTION` (5) e `SUBSCRIPTION_GROUP` (6, gerado automaticamente e não usado); para assinaturas, usar `type: 5` — [SKU Types](https://discord.com/developers/resources/sku#sku-object-sku-types).
- SKU flags: `AVAILABLE` (`1 << 2`), `GUILD_SUBSCRIPTION` (`1 << 7`) e `USER_SUBSCRIPTION` (`1 << 8`) — [SKU Flags](https://discord.com/developers/resources/sku#sku-object-sku-flags).
- Entitlement types: `PURCHASE` (1), `PREMIUM_SUBSCRIPTION` (2), `DEVELOPER_GIFT` (3), `TEST_MODE_PURCHASE` (4), `FREE_PURCHASE` (5), `USER_GIFT` (6) e `PREMIUM_PURCHASE` (7) — [Entitlement Types](https://discord.com/developers/resources/entitlement#entitlement-object-entitlement-types).
- Entitlement tem `sku_id`, `user_id`/`guild_id`, `starts_at`, `ends_at`, `consumed` e `deleted`; `owner_type` distingue guild (1) e user (2) — [Entitlement Object](https://discord.com/developers/resources/entitlement#entitlement-object).
- Subscription tem `sku_ids`, `entitlement_ids`, `renewal_sku_ids`, período atual, `status` (`ACTIVE` 0, `INACTIVE` 1, `ENDING` 2) e `canceled_at` — [Subscription Object](https://discord.com/developers/resources/subscription#subscription-object); [Subscription Statuses](https://discord.com/developers/resources/subscription#subscription-statuses).
- A doc é explícita: **entitlement é a fonte de verdade para acesso**; subscription serve para relatório e ciclo de vida, não para conceder perks — [Implementing App Subscriptions](https://discord.com/developers/monetization/implementing-app-subscriptions).
- Eventos de entitlement vêm pelo Gateway (`ENTITLEMENT_CREATE/UPDATE/DELETE`) e também por webhook events — [Gateway Events — Entitlements](https://discord.com/developers/events/gateway-events#entitlements); [Webhook Events](https://discord.com/developers/events/webhook-events#event-types).
- Há endpoints de test entitlement (`POST /applications/{id}/entitlements` e delete) e `Consume an Entitlement` para consumables — [Create Test Entitlement](https://discord.com/developers/resources/entitlement#create-test-entitlement); [Consume an Entitlement](https://discord.com/developers/resources/entitlement#consume-an-entitlement).
- A migração de entitlements foi concluída em 05/11/2024; a nova Subscription API chegou em 28/08/2024 — [Change Log — Entitlement Migration Completed](https://discord.com/developers/change-log#entitlement-migration-completed); [Change Log — Premium Apps: Entitlement Migration and New Subscription API](https://discord.com/developers/change-log#premium-apps-entitlement-migration-and-new-subscription-api).
- Compras únicas (durable/consumable) e Store chegaram em 24/04/2024; múltiplos tiers de assinatura em 12/12/2024 — [Change Log — One-Time Purchases and Store](https://discord.com/developers/change-log#premium-apps-one-time-purchases-and-store); [Change Log — Multiple Subscription Tiers](https://discord.com/developers/change-log#premium-apps-multiple-subscription-tiers).
- Assinaturas de Premium Apps ficaram disponíveis nos EUA em 26/09/2023 e chegaram a EU/UK em 19/10/2023 — [Change Log — Premium App Subscriptions Available in the US](https://discord.com/developers/change-log#premium-app-subscriptions-available-in-the-us); [Change Log — Premium App Subscriptions Now Available in the EU and UK](https://discord.com/developers/change-log#premium-app-subscriptions-now-available-in-the-eu-and-uk).
- Premium button (estilo 6) usa `sku_id` e não gera interação; `PREMIUM_REQUIRED (10)` está deprecated — [Button Styles](https://discord.com/developers/components/reference#button-button-styles); [Change Log — Premium Button Style](https://discord.com/developers/change-log#premium-apps-new-premium-button-style-deep-linking-url-schemes).

**Soundboard**
- Soundboard foi disponibilizado na API em 20/09/2024; o objeto tem `sound_id`, `name`, `volume`, emoji, `guild_id`, `available` e `user` — [Change Log — Soundboard API](https://discord.com/developers/change-log#soundboard-api); [Soundboard Sound Object](https://discord.com/developers/resources/soundboard#soundboard-sound-object).
- `POST /channels/{id}/send-soundboard-sound` exige `SPEAK` + `USE_SOUNDBOARD` (e `USE_EXTERNAL_SOUNDS` se o som vier de outra guild), além de voice state sem deaf/mute/suppress — [Send Soundboard Sound](https://discord.com/developers/resources/soundboard#send-soundboard-sound).
- Eventos de soundboard vêm no intent `GUILD_EXPRESSIONS` (`1 << 3`), junto com emojis/stickers — [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents).

**Lobby**
- Lobby é o recurso de matchmaking do Social SDK; tem `id`, `application_id`, `metadata`, `members` e `linked_channel` — [Lobby Object](https://discord.com/developers/resources/lobby#lobby-object).
- Em 03/06/2026 foram publicados endpoints HTTP: `PUT /lobbies` (create-or-join por `secret`), mensagens de lobby (send/get) e convites de canal de lobby (single-use, 1 hora) — [Change Log — New Lobby HTTP API Endpoints](https://discord.com/developers/change-log#new-lobby-http-api-endpoints).
- Lobby messages geram webhook events `LOBBY_MESSAGE_CREATE/UPDATE/DELETE` — [Webhook Events — Event Types](https://discord.com/developers/events/webhook-events#event-types).

**Activities, presence e polls**
- Activities são web apps em iframe que usam o Embedded App SDK; o comando `PRIMARY_ENTRY_POINT` abre a Activity no App Launcher — [Activities Overview](https://discord.com/developers/activities/overview); [Entry Point Commands](https://discord.com/developers/interactions/application-commands#entry-point-commands).
- Activities ficaram GA em 26/09/2024; lançar Activity em resposta a interação (`LAUNCH_ACTIVITY`, type 12) chegou em 26/08/2024 — [Change Log — Activities General Availability](https://discord.com/developers/change-log#activities-general-availability); [Change Log — Launching Activities in Response to Interactions](https://discord.com/developers/change-log#launching-activities-in-response-to-interactions).
- Bots atualizam presença com `op 3` (status, activities, afk, since); só podem setar `name`, `state`, `type` e `url` da activity — [Update Presence](https://discord.com/developers/events/gateway-events#update-presence); [Activity Object](https://discord.com/developers/events/gateway-events#activity-object).
- Status types: `online`, `dnd`, `idle`, `invisible`, `offline` — [Status Types](https://discord.com/developers/events/gateway-events#update-presence-status-types).
- Custom status (activity type 4) pode ser omitido de `PRESENCE_UPDATE` se o usuário usa “Friends Only” ou “Friends & Small Servers Only” em guild >200 membros (17/09/2026) — [Change Log — Custom Status Hidden by Profile Privacy Settings](https://discord.com/developers/change-log#custom-status-hidden-by-profile-privacy-settings); [Activity Object](https://discord.com/developers/events/gateway-events#activity-object).
- Rich Presence não é um recurso de bot: é exposto pelo Social SDK (jogos nativos) ou pelo Embedded App SDK (Activities), com campos como details/state/party/assets/buttons — [Rich Presence](https://discord.com/developers/platform/rich-presence); [Activity Object](https://discord.com/developers/events/gateway-events#activity-object).
- Polls são criadas no `poll` de `Create Message`; têm até 10 respostas, pergunta de 300 caracteres, respostas de 55, duração de até 32 dias, `allow_multiselect` e `layout_type` 1 — [Poll Object](https://discord.com/developers/resources/poll#poll-object); [Poll Create Request](https://discord.com/developers/resources/poll#poll-create-request-object).
- Apps **não podem votar** em polls; podem consultar voters (`GET /polls/{id}/answers/{answer_id}`) e encerrar (`POST /polls/{id}/end`) — [Poll Endpoints](https://discord.com/developers/resources/poll#poll-endpoints); [Get Answer Voters](https://discord.com/developers/resources/poll#get-answer-voters); [End Poll](https://discord.com/developers/resources/poll#end-poll).
- Polls são incompatíveis com Components V2: o flag desabilita `poll` — [Change Log — Introducing New Components](https://discord.com/developers/change-log#introducing-new-components-for-messages).
- Polls têm intents `GUILD_MESSAGE_POLLS` (`1 << 24`) e `DIRECT_MESSAGE_POLLS` (`1 << 25`) — [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents).
- Adicionar poll ao editar uma resposta deferred foi permitido em 04/09/2024 — [Change Log — Add Polls when Editing Deferred Interaction Responses](https://discord.com/developers/change-log#add-polls-when-editing-deferred-interaction-responses).

### Inferences
- Monetização exige modelo de “entitlement por usuário e por guild” e verificação em toda interação, além de reconciliar via HTTP; só ouvir Gateway perde eventos se o app estiver offline.
- Premium buttons simplificam o fluxo de compra, mas o wrapper não recebe clique: a API do wrapper deve expor isso como “componente display-only”, não como collector.
- Soundboard e lobby são “novidades” com pouca cobertura em wrappers; são diferenciadores de paridade.
- Polls são simples de criar, mas o wrapper precisa lidar com resultados parciais (`is_finalized=false`) e com a impossibilidade de votar.
- Activities e Rich Presence não pertencem ao mesmo módulo de “presence de bot”; misturar os três conceitos gera API confusa.

### Gaps
- Não encontrei no changelog a data de introdução da API de polls; a página de poll não data o recurso. Não afirmo um ano.
- A doc não explica completamente como o Store/premium apps lida com reembolsos e chargebacks além dos eventos de entitlement; o fluxo é descrito em alto nível.
- Lobby ainda é muito ligado ao Social SDK; não há documentação equivalente para bots “puros” além dos endpoints HTTP publicados em 2026.
- Não há números oficiais de adoção de Premium Apps ou de receita; qualquer estimativa seria especulação.

## 5. Gateway: intents, privileged intents, sharding, cache, resume e “guild subscriptions”

### Takeaway
O Gateway de bots é estável desde 2020–2022: intents, sharding, resume por sessão e cache de membros/presenças são o núcleo. O que mudou recentemente foi o **acesso a privileged intents** (threshold de 10.000 usuários, revisão anual, junho/2026), a exigência de `shard` em `Get Current User Guilds` para large bots (setembro/2026) e a obfuscação de canais (novembro/2026). “Guild subscriptions” não existe como recurso de Gateway para bots; o termo, na API, é de monetização.

### Cited Findings

**Intents e privileged intents**
- Intents são bitfields enviados no `IDENTIFY`; sem o intent, os eventos associados não chegam — [Gateway Intents](https://discord.com/developers/events/gateway#gateway-intents).
- Lista atual: `GUILDS` (0), `GUILD_MEMBERS` (1), `GUILD_MODERATION` (2), `GUILD_EXPRESSIONS` (3), `GUILD_INTEGRATIONS` (4), `GUILD_WEBHOOKS` (5), `GUILD_INVITES` (6), `GUILD_VOICE_STATES` (7), `GUILD_PRESENCES` (8), `GUILD_MESSAGES` (9), `GUILD_MESSAGE_REACTIONS` (10), `GUILD_MESSAGE_TYPING` (11), `DIRECT_MESSAGES` (12), `DIRECT_MESSAGE_REACTIONS` (13), `DIRECT_MESSAGE_TYPING` (14), `MESSAGE_CONTENT` (15), `GUILD_SCHEDULED_EVENTS` (16), `AUTO_MODERATION_CONFIGURATION` (20), `AUTO_MODERATION_EXECUTION` (21), `GUILD_MESSAGE_POLLS` (24), `DIRECT_MESSAGE_POLLS` (25) — [List of Intents](https://discord.com/developers/events/gateway#list-of-intents).
- Privileged intents são `GUILD_PRESENCES`, `GUILD_MEMBERS` e `MESSAGE_CONTENT`; exigem toggle no Developer Portal e, acima do threshold, revisão — [Privileged Intents](https://discord.com/developers/events/gateway#privileged-intents).
- Desde 10/06/2026 o threshold é **10.000 usuários** (não mais 100 servidores), com reaplicação anual e possibilidade de o app continuar crescendo durante a revisão; verificação de app e revisão de intents agora são processos separados — [Change Log — Changes to Privileged Intent Access](https://discord.com/developers/change-log#changes-to-privileged-intent-access-for-discord-apps).
- Passar um privileged intent não configurado fecha a conexão com close code `4014`; intents inválidos usam `4013` — [Privileged Intents — Gateway Restrictions](https://discord.com/developers/events/gateway#gateway-restrictions).
- As restrições de privileged intents também valem para HTTP, independentemente do que foi enviado no `IDENTIFY`; ex.: listar membros exige `GUILD_MEMBERS` — [Privileged Intents — HTTP Restrictions](https://discord.com/developers/events/gateway#http-restrictions).
- `MESSAGE_CONTENT` não é um evento: controla `content`, `embeds`, `attachments`, `components` e `poll` nos payloads; sem ele, os campos vêm vazios, exceto mensagens do próprio app, DMs com o app, menções e o alvo de um message context menu — [Message Content Intent](https://discord.com/developers/events/gateway#message-content-intent).

**Sharding e escala**
- Cada shard suporta no máximo **2.500 guilds**; apps com 2.500+ guilds **devem** habilitar sharding — [Sharding](https://discord.com/developers/events/gateway#sharding).
- A fórmula é `shard_id = (guild_id >> 22) % num_shards`; eventos sem `guild_id` (DMs, subscriptions, entitlements) vão só para o shard 0 — [Sharding](https://discord.com/developers/events/gateway#sharding).
- `max_concurrency` define quantos shards podem iniciar ao mesmo tempo, em buckets `shard_id % max_concurrency`, iniciados em ordem — [Max Concurrency](https://discord.com/developers/events/gateway#max-concurrency).
- Bots com mais de **150.000 guilds** entram em large bot sharding; o número de shards precisa ser múltiplo do valor informado, e o session start limit sobe para `max(2000, (guild_count / 1000) * 5)` por dia — [Sharding for Large Bots](https://discord.com/developers/events/gateway#sharding-for-large-bots).
- Desde 15/09/2026, large bots precisam passar `shard` em `Get Current User Guilds` e buscar cada shard de `0` a `max_concurrency - 1` — [Change Log — Shard Param Required](https://discord.com/developers/change-log#shard-param-required-for-get-current-user-guilds-with-large-bot-sharding).
- O limite de `IDENTIFY` é 1.000 por 24h, global entre shards, sem contar `RESUME`; estourar pode resetar o token — [Identifying](https://discord.com/developers/events/gateway#identifying).
- O Gateway aceita 120 eventos por conexão a cada 60s; apps que passam são desconectados — [Rate Limiting](https://discord.com/developers/events/gateway#rate-limiting).

**Cache de membros e presenças**
- Ao conectar, guilds começam `unavailable` e viram `GUILD_CREATE` quando ficam disponíveis — [Guild Availability](https://discord.com/developers/events/gateway#guild-availability).
- Sem `GUILD_PRESENCES`, ou em guilds com mais de **75k membros**, o `GUILD_CREATE` só traz membros em voz e o próprio bot; acima de `large_threshold`, só membros online/com role/com nickname/em voz — [Request Guild Members](https://discord.com/developers/events/gateway-events#request-guild-members).
- `Request Guild Members` (op 8) devolve `GUILD_MEMBERS_CHUNK` com até 1.000 membros; `query`/`user_ids` limitam a 100; listar todos exige `GUILD_MEMBERS`; presences exigem `GUILD_PRESENCES` — [Request Guild Members](https://discord.com/developers/events/gateway-events#request-guild-members).
- Um rate limit novo para “request all guild members” foi introduzido em 14/08/2025 — [Change Log — Rate Limit for Request Guild Members](https://discord.com/developers/change-log#introducing-rate-limit-when-requesting-all-guild-members).
- A doc recomenda cachear apenas o necessário; `MESSAGE_CREATE` já traz o member completo em muitos casos — [Tracking State](https://discord.com/developers/events/gateway#tracking-state).

**Resume e sessão**
- O `READY` traz `session_id` e `resume_gateway_url`; o resume usa os dois mais o último `s` (sequence) — [Preparing to Resume](https://discord.com/developers/events/gateway#preparing-to-resume).
- O resume deve usar `resume_gateway_url`, não a URL inicial, para evitar desconexões frequentes — [Resuming](https://discord.com/developers/events/gateway#resuming).
- Se o resume falhar, vem `INVALID_SESSION` (op 9); com `d=false`, é preciso reconectar e re-identificar — [Resuming](https://discord.com/developers/events/gateway#resuming).
- O Gateway suporta JSON e ETF, com `zlib-stream` ou `zstd-stream` como compressão de transporte — [Encoding and Compression](https://discord.com/developers/events/gateway#encoding-and-compression); [Transport Compression](https://discord.com/developers/events/gateway#transport-compression).
- Sessões específicas por resume URL foram introduzidas em 09/08/2022 — [Change Log — Session-specific Gateway Resume URLs](https://discord.com/developers/change-log#session-specific-gateway-resume-urls).

**“Guild subscriptions”**
- Na API de bots, não há um recurso de Gateway chamado “guild subscriptions”; a inscrição por guild é controlada por intents e pelo cache. O termo “Guild Subscription” aparece na monetização: SKU com flag `GUILD_SUBSCRIPTION` (`1 << 7`), entitlement com `owner_type=1` e benefícios para todos os membros da guild — [SKU Flags](https://discord.com/developers/resources/sku#sku-object-sku-flags); [Entitlement Object](https://discord.com/developers/resources/entitlement#entitlement-object).
- A doc do Gateway menciona que eventos de subscription/entitlement, por não terem `guild_id`, são roteados ao shard 0 — [Sharding](https://discord.com/developers/events/gateway#sharding).

### Inferences
- Um wrapper moderno precisa de sharding automático com `max_concurrency`, resume com `resume_gateway_url` e um cache que saiba diferenciar “membro ausente” de “membro offline/não carregado”.
- O threshold de 10k usuários torna privileged intents uma decisão de produto, não só de configuração; wrappers devem expor isso claramente e evitar exigir `MESSAGE_CONTENT` por padrão.
- A obfuscação de canais de 2026 exige que o cache trate `CHANNEL_OBFUSCATED` como “canal invisível”, não como nome real.
- “Guild subscriptions” no Gateway é provavelmente uma confusão com monetização; o wrapper não deve inventar uma API de subscription por guild no gateway.

### Gaps
- Não há um opcode/documento oficial de “guild subscriptions” para bots; se a intenção era o mecanismo de subscriptions usado pelo cliente, ele não está documentado na seção de bots.
- O valor numérico do rate limit global de HTTP não é publicado; só o comportamento.
- O limite de guilds por shard é 2.500, mas a doc não diz o limite máximo de shards por app.
- Não há dados oficiais de latência de resume ou de perda de eventos; qualquer número seria inventado.

## 6. Voz: encryption modes, vídeo, screen share e recebimento de áudio

### Takeaway
A voz de bots é áudio por UDP com Opus, sobre um Voice Gateway separado (v8). Desde 2024 há duas camadas de criptografia: transporte (AEAD AES-256-GCM-RTPSIZE preferido, XChaCha20-Poly1305-RTPSIZE obrigatório) e E2EE DAVE (MLS, opcodes 21–31). Receber áudio é possível e documentado; **enviar vídeo/screen share como bot não é exposto pela API documentada** — o Voice State só reporta `self_video`/`self_stream`, e o `Update Voice State` só aceita mute/deaf.

### Cited Findings

**Conexão e protocolo**
- O Voice Gateway usa versão 8; a v3 adicionou vídeo, mas a doc atual só garante opcodes da v8 — [Voice Gateway Versioning](https://discord.com/developers/topics/voice-connections#voice-gateway-versioning).
- O fluxo é: `VOICE_STATE_UPDATE` → `VOICE_SERVER_UPDATE` (endpoint + token) → WebSocket de voz → `Identify` (op 0) → `Ready` (op 2) → UDP → `Select Protocol` (op 1) → `Session Description` (op 4) — [Connecting to Voice](https://discord.com/developers/topics/voice-connections#connecting-to-voice).
- O `Identify` de voz inclui `server_id`, `user_id`, `session_id`, `token` e `max_dave_protocol_version` — [Voice Identify](https://discord.com/developers/topics/voice-connections#establishing-a-voice-websocket-connection).
- Heartbeat da v8 inclui `seq_ack`; há resume com buffer e `Resume` (op 7) — [Heartbeating](https://discord.com/developers/topics/voice-connections#heartbeating); [Resuming Voice Connection](https://discord.com/developers/topics/voice-connections#resuming-voice-connection).
- O áudio enviado é Opus, 48 kHz, stereo, em pacotes RTP com header e payload criptografado — [Transport Encryption and Sending Voice](https://discord.com/developers/topics/voice-connections#transport-encryption-and-sending-voice).
- É obrigatório enviar `Speaking` (op 5) antes de mandar áudio, ou a conexão cai por SSRC inválido; `delay` deve ser 0 para bots — [Speaking](https://discord.com/developers/topics/voice-connections#speaking).

**Modos de criptografia**
- Modos atuais: `aead_aes256_gcm_rtpsize` (preferido), `aead_xchacha20_poly1305_rtpsize` (**obrigatório**), e os XSalsa20 (`xsalsa20_poly1305`, `_suffix`, `_lite`, `_lite_rtpsize`) e AEAD sem RTP size, todos **deprecated** — [Transport Encryption Modes](https://discord.com/developers/topics/voice-connections#transport-encryption-modes).
- Os modos deprecated deixaram de ser aceitos em **18/11/2024** — [Transport Encryption Modes — Warning](https://discord.com/developers/topics/voice-connections#transport-encryption-modes).
- O servidor sempre inclui `aead_xchacha20_poly1305_rtpsize`; `aead_aes256_gcm_rtpsize` depende de hardware — [Transport Encryption Modes](https://discord.com/developers/topics/voice-connections#transport-encryption-modes).
- A doc de “Voice Encryption Modes” foi publicada em 13/08/2024, junto com a Voice Gateway v8 e a depreciação das versões &lt; 4 — [Change Log — Voice Encryption Modes](https://discord.com/developers/change-log#voice-encryption-modes); [Change Log — Voice Gateway Version 8](https://discord.com/developers/change-log#voice-gateway-version-8-and-deprecation-of-versions-4).

**DAVE / E2EE**
- Desde setembro de 2024, Discord migra voz e vídeo em DMs, GDMs, canais de voz e Go Live para E2EE com o protocolo DAVE — [End-to-End Encryption (DAVE Protocol)](https://discord.com/developers/topics/voice-connections#end-to-end-encryption-dave-protocol).
- DAVE usa MLS; os opcodes 21–31 cobrem prepare transition, execute transition, epoch, key package, proposals, commit/welcome, welcome e invalid commit — [DAVE Protocol](https://discord.com/developers/topics/voice-connections#end-to-end-encryption-dave-protocol).
- O protocolo é especificado em `daveprotocol.com` e tem implementação open-source `discord/libdave` — [DAVE Protocol](https://discord.com/developers/topics/voice-connections#end-to-end-encryption-dave-protocol).
- Frames OPUS são cifrados com AES-128-GCM, tag truncada em 8 bytes, nonce ULEB128 e magic marker `0xFAFA` — [Audio Frame E2EE](https://discord.com/developers/topics/voice-connections#audio-frame-e2ee).
- DAVE foi anunciado em 17/09/2024; a doc diz que Discord está migrando as chamadas para E2EE e recomenda implementar o suporte quanto antes para uma transição suave — [Change Log — Voice End-to-End Encryption (DAVE Protocol)](https://discord.com/developers/change-log#voice-end-to-end-encryption-dave-protocol); [DAVE Protocol](https://discord.com/developers/topics/voice-connections#end-to-end-encryption-dave-protocol).

**Recebimento de áudio**
- Por padrão o servidor envia o áudio de **todos** os usuários do canal; `Media Sink Wants` (op 15) permite mapear SSRC → 0–100 e filtrar (0 = não receber; 100 = receber; valores intermediários só fazem sentido para vídeo) — [Media Sink Wants](https://discord.com/developers/topics/voice-connections#media-sink-wants).
- O `Speaking` recebido (op 5) traz `user_id` e `ssrc`, permitindo associar pacotes ao usuário — [Speaking](https://discord.com/developers/topics/voice-connections#speaking).
- O recebimento exige socket UDP, decriptação por modo de transporte e decode Opus; a doc descreve o formato do pacote e a necessidade de tratar UDP hole punching/IP discovery — [Connecting to Voice](https://discord.com/developers/topics/voice-connections#connecting-to-voice); [IP Discovery](https://discord.com/developers/topics/voice-connections#ip-discovery).
- `Media Sink Wants` está disponível desde a voice gateway v5 — [Media Sink Wants](https://discord.com/developers/topics/voice-connections#media-sink-wants).

**Vídeo e screen share**
- O Voice State Object expõe `self_stream` (“Go Live”) e `self_video` (câmera), mas são campos de leitura do estado do usuário — [Voice State Object](https://discord.com/developers/resources/voice#voice-state-object).
- O `Update Voice State` (op 4) só aceita `guild_id`, `channel_id`, `self_mute` e `self_deaf`; não há campo para iniciar vídeo ou stream — [Update Voice State](https://discord.com/developers/events/gateway-events#update-voice-state).
- A doc de voz só descreve envio/recebimento de áudio Opus; vídeo aparece apenas como parte da migração E2EE e do estado do usuário, não como mídia enviável por bot — [Voice Connections](https://discord.com/developers/topics/voice-connections).
- Endpoints de voice state (`GET /guilds/{id}/voice-states/{user_id}`, `PATCH` para mover/mute) foram adicionados em 05/08/2024 — [Change Log — Voice State Endpoints](https://discord.com/developers/change-log#voice-state-endpoints); [Voice Resource](https://discord.com/developers/resources/voice).
- Status de canal de voz e start time têm endpoints e eventos próprios (`VOICE_CHANNEL_STATUS_UPDATE`, `VOICE_CHANNEL_START_TIME_UPDATE`) — [Gateway Intents](https://discord.com/developers/events/gateway#list-of-intents); [Set Voice Channel Status](https://discord.com/developers/resources/channel#set-voice-channel-status).

### Inferences
- Um cliente de voz moderno precisa de: WebSocket v8, UDP, AEAD AES-256-GCM/XChaCha20, Opus, DAVE/MLS e um jitter buffer por usuário. Só “tocar áudio” não é suficiente.
- O recebimento é viável, mas é a parte mais cara: exige mapear SSRC, decriptar, decodificar e lidar com perda/reordenação; a doc não impõe um algoritmo de jitter buffer.
- Não há caminho documentado para um bot enviar vídeo ou screen share; se um wrapper promete isso, está fora da API oficial ou usa cliente não-bot.
- DAVE é requisito de conformidade, não feature opcional: sem ele, o bot não participa de chamadas novas em modo E2EE.
- O wrapper deve separar “voice connection” de “audio player” e “audio receiver”; misturar os três dificulta testar e trocar codecs.

### Gaps
- Não há declaração oficial explícita de que bots **não podem** enviar vídeo; a conclusão vem da ausência de campos no op 4 e de a doc só descrever áudio. Trate como inferência forte, não como quote.
- A doc não define um limite de qualidade/bitrate para vídeo de bots, porque não expõe envio.
- Não há especificação oficial de jitter buffer, PLC ou mixing; cada biblioteca implementa do seu jeito.
- O recebimento de áudio é documentado no nível de pacote, mas a doc não cobre sinks de alto nível (ex.: escrever em arquivo, stream PCM); isso fica para o wrapper.
