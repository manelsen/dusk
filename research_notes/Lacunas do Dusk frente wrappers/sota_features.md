# Recursos state of the art em wrappers de Discord (novembro de 2026)

## Panorama de versões e estado dos projetos

### Takeaway
Em novembro de 2026, as referências estáveis são discord.py 2.7.1, discord.js 14.28.1, serenity 0.12.5, twilight 0.18.0, hikari 2.7.0 e nyxx 6.9.1. O "estado da arte" já inclui Components V2, modais V2, DAVE na voz, monetização/entitlements, soundboard e observabilidade por tracing; discord.js 15 e serenity 0.13 ainda não têm release estável.

### Cited Findings
- discord.py 2.7.1 foi publicado em 3 de março de 2026; o README descreve a biblioteca como "async ready", com "proper rate limit handling" e otimizada em velocidade e memória — [PyPI](https://pypi.org/project/discord.py/); [README](https://github.com/Rapptz/discord.py).
- O changelog do discord.py cobre até v2.7.1 e registra DAVE para voz e novos componentes de modal em 2.7.0 — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- discord.js tem 14.28.1 como última release estável; a série 15 existe apenas como builds de desenvolvimento (`15.0.0-dev.*`, publicadas em setembro de 2026) — [Releases](https://github.com/discordjs/discord.js/releases); [npm dev](https://www.npmjs.com/package/discord.js/v/15.0.0-dev.1789948999-5b4ffe60f?activeTab=readme).
- O milestone "discord.js 15.0.0" está marcado como 94% concluído e sem data de entrega; não há stable v15 — [Milestone 141](https://github.com/discordjs/discord.js/milestone/141?closed=1).
- A documentação oficial do discord.js exige Node.js 24.17.0 ou superior — [Docs](https://discord.js.org/docs/packages/discord.js/main). O README publicado no npm ainda diz "Node.js 18 or newer", o que conflita com a documentação atual — [npm](https://www.npmjs.com/package/discord.js).
- serenity tem 0.12.5 como última release; a documentação `next` (branch principal) já mostra `CreateComponent` com componentes V2, mas a página equivalente em `docs.rs/serenity/latest` retorna 404, indicando que isso ainda não está na 0.12.5 — [Releases](https://github.com/serenity-rs/serenity/releases); [CreateComponent (next)](https://serenity-rs.github.io/serenity/next/serenity/builder/enum.CreateComponent.html); [docs.rs latest (404)](https://docs.rs/serenity/latest/serenity/builder/enum.CreateComponent.html).
- twilight está na série 0.18.0, com crates separados por responsabilidade (gateway, http, cache, lavalink, validação) — [Releases](https://github.com/twilight-rs/twilight/releases); [Overview](https://twilight.rs/).
- hikari 2.7.0 foi lançado em 25 de outubro de 2026 e declara suporte a Python 3.15 — [Releases](https://github.com/hikari-py/hikari/releases).
- nyxx está em 6.9.1, publicado em 10 de agosto de 2026, com SDK Dart `>=3.1.0 <4.0.0` — [pub.dev API](https://pub.dev/api/packages/nyxx); [Changelog](https://pub.dev/packages/nyxx/changelog).

### Inferences
- O mercado está convergindo para duas camadas: wrappers "batteries-included" (discord.py, discord.js, serenity+poise, hikari, nyxx) e ecossistemas de baixo nível componíveis (twilight). Um wrapper state of the art precisa cobrir a API bruta e oferecer uma camada de comando/UI produtiva.
- A ausência de stable no discord.js 15 e no serenity 0.13 significa que funcionalidades mais novas (ex.: Components V2 no serenity) podem estar disponíveis apenas em branch, não em release — um critério importante ao comparar "suporte" entre bibliotecas.

### Gaps
- Não encontrei data de publicação de serenity 0.12.5 nem de twilight 0.18.0 nas páginas de releases consultadas.
- Não há informação oficial consolidada sobre a estratégia de longo prazo do nyxx para voz nativa; o pacote oficial de voz é o `nyxx_lavalink`.

## 1. Quais recursos de aplicação de comandos existem

### Takeaway
O conjunto mínimo atual é: slash commands + user/message context menus, subcomandos/grupos, opções tipadas com choices e autocomplete, localização, botões com todos os estilos (incluindo link e premium/SKU), selects de string/usuário/cargo/mencionável/canal, modais V1 e V2 (label, selects, upload de arquivo, checkbox/radio) e Components V2 (container, section, text display, thumbnail, media gallery, file, separator). As bibliotecas com framework de alto nível documentam esse núcleo; a diferença está em quão alto nível é a API e se Components V2/modais V2 já estão em release estável.

### Cited Findings

**discord.py**
- A referência de interações lista `Command`, `ContextMenu`, `Group`, `Parameter`, `Transformer`, `Choice`, `Namespace` e `Translations`, além de `InteractionResponse.autocomplete()` — ou seja, slash commands, context menus, grupos/subcomandos, opções transformadas e autocomplete são cidadãos de primeira classe — [Interactions API](https://discordpy.readthedocs.io/en/stable/interactions/api.html).
- A mesma referência lista `Button`, `SelectMenu`, `ChannelSelect`, `RoleSelect`, `MentionableSelect`, `UserSelect`, `TextInput`, `Modal`, `LayoutView`, `DynamicItem`, `Label`, `FileUpload`, `RadioGroup`, `Checkbox` e `CheckboxGroup` — [Interactions API](https://discordpy.readthedocs.io/en/stable/interactions/api.html).
- Components V2 chegaram na v2.6.0 com `ui.LayoutView` e as contrapartes `Section`, `TextDisplay`, `Thumbnail`, `MediaGallery`, `File`, `Separator`, `Container` e `ActionRow`, mantendo compatibilidade com `ui.View` — [Changelog v2.6.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A primeira fase dos modais V2 (selects dentro de modais e `ui.Label`) chegou na v2.6.0; a v2.7.0 adicionou `CheckboxGroup`, `Checkbox`, `RadioGroup` e os respectivos options — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- `ButtonStyle.premium` e `ui.Button.sku_id` foram adicionados junto com SKUs/entitlements na v2.4.0 — [Changelog v2.4.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).

**discord.js**
- Components V2 foram adicionados na release 14.19.0 ("Components v2 in v14"), junto com soundboard — [Release 14.19.0](https://github.com/discordjs/discord.js/releases/tag/14.19.0).
- A biblioteca se apresenta como "100% coverage of the Discord API", com builders para payloads (`@discordjs/builders`) — [Docs](https://discord.js.org/docs/packages/discord.js/main); [Builders](https://discord.js.org/docs/packages/builders/main).
- A release 14.28.0 adicionou `permissions` e `appPermissions` em `BaseChannel` e "invite target users and role" — [Releases](https://github.com/discordjs/discord.js/releases).
- O guia oficial cobre `EmbedBuilder` e `AttachmentBuilder`, mas a página consultada é a versão "legacy" do guia — [Guia de embeds](https://discordjs.guide/legacy/popular-topics/embeds).

**serenity**
- A documentação `next` define `CreateComponent` com `ActionRow`, `Section`, `TextDisplay`, `MediaGallery`, `File`, `Separator`, `Container` e `Label`, e exige `MessageFlags::IS_COMPONENTS_V2` para enviar V2 — [CreateComponent](https://serenity-rs.github.io/serenity/next/serenity/builder/enum.CreateComponent.html).
- Como a página equivalente em `docs.rs/serenity/latest` retorna 404, Components V2 não estão disponíveis na release estável 0.12.5 — [docs.rs latest](https://docs.rs/serenity/latest/serenity/builder/enum.CreateComponent.html); [Releases](https://github.com/serenity-rs/serenity/releases).
- O framework padrão foi depreciado na 0.12.1; a própria serenity recomenda migrar para application commands e usar `poise`, que suporta prefix e slash commands com o macro `#[command]` — [Release 0.12.1](https://github.com/serenity-rs/serenity/releases).
- A 0.12.3 adicionou "Premium Buttons" (botões que levam à página de compra de um SKU) e estabilizou User Apps — [Release 0.12.3](https://github.com/serenity-rs/serenity/releases).
- A 0.12.2 adicionou suporte a Message Polls (leitura e envio) — [Release 0.12.2](https://github.com/serenity-rs/serenity/releases).

**twilight**
- twilight é deliberadamente um ecossistema de baixo nível: "you want the freedom to structure things how you want"; a própria documentação recomenda serenity para quem quer abordagem "batteries-included" — [Overview](https://twilight.rs/).
- A 0.18.0 adicionou builders de `InteractionResponse` e componentes checkbox — [Releases](https://github.com/twilight-rs/twilight/releases).
- A validação de comandos trata contagem de caracteres em opções e totais de comando, o que indica suporte a comandos com limites validados — [twilight-validate 0.18.0](https://github.com/twilight-rs/twilight/releases).

**hikari**
- A 2.6.0 passou a adicionar automaticamente o flag de Components V2 nas respostas de interação — [Release 2.6.0](https://github.com/hikari-py/hikari/releases).
- A 2.4.0 tornou `PREMIUM` buttons a forma suportada de upsell, removendo `PREMIUM_REQUIRED` — [Release 2.4.0](https://github.com/hikari-py/hikari/releases).
- A API tipada de `hikari.impl.shard` expõe parâmetros como `intents`, `capabilities`, `shard_id` e `shard_count`, o que reflete a ênfase em tipos explícitos — [GatewayShardImpl](https://docs.hikari-py.dev/en/stable/reference/hikari/impl/shard/).

**nyxx**
- Components V2 foram implementados em março de 2025 — [Changelog](https://pub.dev/packages/nyxx/changelog).
- Modais V2 foram implementados em fases: fase 1 (label/selects) em agosto de 2025; fases 2 (selects), 3 (upload de arquivo) e 4 (radio/checkbox groups) em janeiro de 2026 — [Changelog](https://pub.dev/packages/nyxx/changelog).
- O framework de comandos é um pacote separado, `nyxx_commands` — [pub.dev nyxx](https://pub.dev/packages/nyxx).

### Inferences
- O "state of the art" em comandos já não é só slash/context menu: a expectativa passou a incluir localização, instalação guild/user, botões premium e uma árvore de comandos sincronizável.
- Para um wrapper novo, a maior lacuna competitiva não é ter slash commands, mas ter uma API de UI que una V1 e V2 sem obrigar o usuário a montar JSON manualmente.
- serenity é o caso mais claro de defasagem entre branch e release: a arquitetura V2 existe, mas ainda não é utilizável em 0.12.5.

### Gaps
- Não encontrei documentação oficial do discord.js que enumere explicitamente `RoleSelectMenuBuilder`, `ChannelSelectMenuBuilder` e `MentionableSelectMenuBuilder`; a cobertura é inferida do pacote de builders e da promessa de 100% da API.
- Não encontrei fonte oficial sobre suporte a modais V2 (selects/upload/radio) no discord.js nem no serenity estável.
- Não encontrei fonte oficial que confirme autocomplete e subcomandos no `nyxx_commands`; a existência do framework é citada, mas a lista de recursos não foi verificada.

## 2. Como tratam gateway: sharding, intents, reconnect/resume, heartbeats, backpressure, cache, presença e threads/fóruns

### Takeaway
Sharding, intents, resume e heartbeat são padrão nas bibliotecas que documentam o gateway; nyxx documenta shards, mas não detalha auto-sharding nos trechos consultados. A diferença está no modelo de concorrência e no controle de cache: serenity e hikari oferecem sharding integrado com configuração; discord.js usa processos/workers via `ShardingManager`; twilight expõe um stream de eventos pull-based e cache separado, o que favorece backpressure explícito; nyxx usa gateway com shards e compression ZStd. Presença de membros e eventos de thread/fórum são suportados, mas com estratégias distintas de chunking e cache.

### Cited Findings

**discord.py**
- `AutoShardedClient` existe e recebeu `fetch_session_start_limits()` na v2.5.0 e um parâmetro de timeout de conexão de shard na v2.4.0 — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A v2.6.0 corrigiu um bug em que `compression.zstd` não funcionava quando o Discord não enviava informação de encoding, e a v2.7.1 corrigiu o fechamento do websocket ao reconectar durante polling — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A v2.7.1 também corrigiu um caso raro de `Client.latency` incorreto por não atualizar o estado de heartbeat — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- `Intents.polls`, `guild_polls` e `dm_polls` foram adicionados na v2.4.0; `Intents.expressions` e o alias `emojis` na v2.5.0 — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A v2.5.0 adicionou `on_raw_presence_update()` com `enable_raw_presences`, justamente para presença que não depende do cache — [Changelog v2.5.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A v2.6.0 adicionou `ForumChannel.members` e corrigiu `Thread.applied_tags` vazio em canais de mídia; a v2.7.0 adicionou `silent` em `ForumChannel.create_thread()` — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).

**discord.js**
- `ShardingManager` gerencia shards em processos filhos ou worker threads, com `shardList`/`totalShards` automáticos, `respawn` e comunicação com o processo mestre — [ShardingManager](https://discord.js.org/docs/packages/discord.js/main/ShardingManager:Class).
- `Client` aceita `GatewayIntentBits`; a documentação de exemplo usa `GatewayIntentBits.Guilds` — [Docs](https://discord.js.org/docs/packages/discord.js/main).
- A 14.27.0 emite `voiceServerUpdate` e adiciona `maximumStageBitrate`; a 14.28.0 adiciona `permissions` e `appPermissions` em `BaseChannel` — [Releases](https://github.com/discordjs/discord.js/releases).
- A compressão WebSocket é opcional via `zlib-sync`, e `bufferutil` é opcional para performance — [Docs](https://discord.js.org/docs/packages/discord.js/main).

**serenity**
- A documentação de gateway explica que sharding é obrigatório a partir de 2.500 guildas e recomenda cerca de 1.000 guildas por shard; oferece `start_autosharded`, `start_shard`, `start_shards` e `start_shard_range` — [Gateway](https://docs.rs/serenity/latest/serenity/gateway/index.html).
- `Shard` expõe `heartbeat_interval`, `last_heartbeat_sent`, `last_heartbeat_ack`, `latency` e `reconnect()`; o reconnect é determinístico: envia RESUME se ainda houver `session_id`, caso contrário IDENTIFY — [Shard](https://docs.rs/serenity/latest/serenity/gateway/struct.Shard.html).
- `Shard::chunk_guild()` solicita membros em chunks para guildas grandes (250+) e atualiza o cache automaticamente quando a feature `cache` está ativa — [Shard](https://docs.rs/serenity/latest/serenity/gateway/struct.Shard.html).
- O cache permite configurar `max_messages` e, desde 0.12, `time_to_live`, `cache_guilds`, `cache_channels` e `cache_users`; métodos retornam `CacheRef` para reduzir clones e deadlocks — [Cache](https://docs.rs/serenity/latest/serenity/cache/struct.Cache.html); [Release 0.12.0](https://github.com/serenity-rs/serenity/releases).
- A 0.12.5 corrigiu o tratamento de heartbeat no gateway e adicionou `get_user_voice_state` — [Release 0.12.5](https://github.com/serenity-rs/serenity/releases).

**twilight**
- `twilight-gateway` é "uma implementação das sessões de sharding do gateway"; múltiplos shards são criados com a função `bucket`, e `EventTypeFlags` permite filtrar eventos para reduzir carga — [twilight_gateway](https://api.twilight.rs/twilight_gateway/).
- O shard expõe `Latency`, `Session`, `CommandRatelimiter` e `ShardState`; o consumo é por stream (`shard.next_event(...).await`), o que dá ao chamador controle natural de ritmo/backpressure — [twilight_gateway](https://api.twilight.rs/twilight_gateway/); [Overview](https://twilight.rs/).
- A compressão de transporte é Zstandard por padrão, com opção Zlib — [twilight_gateway](https://api.twilight.rs/twilight_gateway/).
- O cache é um crate separado (`twilight-cache-inmemory`), com `ResourceType` para escolher o que cachear, `message_cache_size`, estatísticas e calculadora de permissões opcional — [twilight_cache_inmemory](https://api.twilight.rs/twilight_cache_inmemory/).
- A 0.18.0 adicionou `channel_type` ao evento de criação de mensagem, `total_message_sent` e flags de configuração de threads de fórum — [Releases](https://github.com/twilight-rs/twilight/releases).

**hikari**
- `GatewayShardImpl` recebe `intents`, `capabilities`, `large_threshold`, `shard_id`, `shard_count`, `data_format` e configurações de compressão; expõe `heartbeat_latency`, `is_connected` e `request_guild_members` — [GatewayShardImpl](https://docs.hikari-py.dev/en/stable/reference/hikari/impl/shard/).
- `request_guild_members` permite chunk por query, lista de usuários ou lista completa, com `include_presences`; exige `GUILD_MEMBERS` e, para lista completa, `GUILD_PRESENCES` — [GatewayShardImpl](https://docs.hikari-py.dev/en/stable/reference/hikari/impl/shard/).
- A 2.6.0 adicionou suporte ao evento `RATE_LIMITED` do gateway, com `ShardRateLimitedEvent` e `RequestGuildMembersRateLimitedEvent`, além de `startup_window_delay` para espaçar janelas de inicialização de shards — [Release 2.6.0](https://github.com/hikari-py/hikari/releases); [2.3.3](https://github.com/hikari-py/hikari/releases).
- A 2.6.0 adicionou `GatewayCapabilities.CHANNEL_OBFUSCATION`, um opt-in temporário para o novo comportamento de canais privados do Discord — [Release 2.6.0](https://github.com/hikari-py/hikari/releases).
- A 2.7.0 corrigiu o cache para não descartar guildas que só têm stickers ou threads, e para processar `GUILD_STICKERS_UPDATE` quando só o componente de stickers está habilitado — [Release 2.7.0](https://github.com/hikari-py/hikari/releases).

**nyxx**
- A entrada de 05/02/2026 do changelog mudou o padrão do gateway de JSON comprimido com ZLib para ETF comprimido com ZStd, e adicionou suporte a ZStd — [Changelog](https://pub.dev/packages/nyxx/changelog).
- A mesma entrada adicionou suporte ao evento `RATE_LIMITED` do gateway, a eventos de soundboard e a eventos de assinatura — [Changelog](https://pub.dev/packages/nyxx/changelog).
- A mesma entrada expôs `done` futures em `Nyxx`, `HttpHandler`, `Gateway` e `Shard` para acompanhar shutdown e erros, e `connectGateway` só retorna quando um shard conectou — [Changelog](https://pub.dev/packages/nyxx/changelog).
- A versão de 11/03/2025 passou a tratar `abnormalClosure` em conexões de shard — [Changelog](https://pub.dev/packages/nyxx/changelog).
- A entrada de 11/03/2025 adicionou `GatewayIntents.guildExpressions` e depreciou `guildEmojisAndStickers` — [Changelog](https://pub.dev/packages/nyxx/changelog).

### Inferences
- Backpressure é tratado de forma implícita na maioria: bibliotecas orientadas a eventos disparam handlers/tasks e deixam o usuário limitar concorrência; twilight é a única que expõe o gateway como stream pull-based, tornando o controle explícito.
- Cache de estado é o principal divisor de águas: serenity e twilight permitem escolher recursos e TTL/tamanho; discord.py e discord.js tendem a cachear por padrão com opções de sweep; hikari e nyxx oferecem componentes de cache configuráveis.
- Presença de membros em guildas grandes depende de chunking explícito (serenity/hikari) ou de intents privilegiadas; não é "de graça" em nenhuma delas.

### Gaps
- Não encontrei documentação oficial que descreva a política de backpressure de discord.py, discord.js, serenity, hikari ou nyxx em termos de fila/limite; as afirmações acima são inferências a partir do modelo de eventos.
- Não encontrei fonte oficial sobre sharding no nyxx (quantidade de shards, auto-shard, buckets); o changelog só cita conexões de shard.
- Não encontrei fonte oficial sobre eventos de fórum/thread específicos no discord.js além dos releases gerais; a cobertura é presumida pela promessa de 100% da API.
- Não há números oficiais de latência/throughput para comparar gateways.

## 3. REST: rate limiting, retries, webhooks, uploads, embeds, polls, threads, fóruns, automod, entitlements/SKUs, soundboard, onboarding

### Takeaway
Rate limiting proativo por bucket e limite global é o padrão documentado nas bibliotecas que expõem a camada REST. As bibliotecas consultadas cobrem webhooks, uploads multipart, embeds, threads/fóruns, polls e monetização/entitlements em algum grau; soundboard e onboarding são mais recentes e variam. A diferença está na granularidade do controle (fila, retries, timeout, eventos de rate limit) e na exposição de endpoints novos como busca de mensagens e voice channel status.

### Cited Findings

**discord.py**
- O README lista "proper rate limit handling" como recurso principal — [README](https://github.com/Rapptz/discord.py).
- A v2.6.0 corrigiu o cálculo de chaves de rate limit com hash e buckets que podiam ficar presos — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- Polls foram adicionadas na v2.4.0, com `Poll`, `PollAnswer`, `Message.end_poll()` e eventos de voto — [Changelog v2.4.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- SKUs/entitlements foram adicionados na v2.4.0 (`SKU`, `Entitlement`, `Client.fetch_skus`, `Client.entitlements`, `Interaction.entitlements`); subscriptions chegaram na v2.5.0 — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- Soundboard e efeitos de VC chegaram na v2.5.0, com `send_sound()`, `fetch_soundboard_sounds()` e eventos `on_soundboard_sound_*` — [Changelog v2.5.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- Onboarding de guildas foi adicionado na v2.6.0 — [Changelog v2.6.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- Webhooks ganharam suporte a views stateless na v2.5.0 e correção de `edit_message()` com `view` na v2.7.0 — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- O novo endpoint de pins virou iterador assíncrono na v2.6.0 — [Changelog v2.6.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).

**discord.js**
- `REST` mantém `globalRemaining`, `globalDelay` e `globalReset`, cacheia hashes de bucket e usa `SequentialHandler` ou `BurstHandler` conforme a rota; a fila é explícita (`queueRequest`) — [REST.ts](https://github.com/discordjs/discord.js/blob/main/packages/rest/src/lib/REST.ts).
- O mesmo código monta `FormData` para uploads, inferindo content-type por magic bytes e anexando `payload_json` — [REST.ts](https://github.com/discordjs/discord.js/blob/main/packages/rest/src/lib/REST.ts).
- A 14.19.0 adicionou soundboard à v14 — [Release 14.19.0](https://github.com/discordjs/discord.js/releases/tag/14.19.0).
- A 14.26.5 adicionou busca de mensagens em guildas (`Support message search`) — [Releases](https://github.com/discordjs/discord.js/releases).
- A 14.27.0 adicionou `fetchMemberCounts` em `RoleManager`, coletáveis em `GuildMember`, `fetchActivityInstance` e estrutura de "authorizing integration owners" — [Releases](https://github.com/discordjs/discord.js/releases).
- A 14.28.0 adicionou `permissions`/`appPermissions` por canal e "invite target users and role" — [Releases](https://github.com/discordjs/discord.js/releases).
- O guia oficial documenta limites de embeds (10 por mensagem, 6000 caracteres somados, 25 fields) — [Guia de embeds](https://discordjs.guide/legacy/popular-topics/embeds).

**serenity**
- A 0.11.6 adicionou um evento de rate limit HTTP e `EventHandler::ratelimit` — [Release 0.11.6](https://github.com/serenity-rs/serenity/releases).
- A 0.12.5 adicionou "Consume Entitlement endpoint" e campos faltantes de SKUs/Entitlements, além de soundboard e role member counts — [Release 0.12.5](https://github.com/serenity-rs/serenity/releases).
- A 0.12.3 adicionou builder para Get Entitlements, respostas de interação com polls e User Apps estável — [Release 0.12.3](https://github.com/serenity-rs/serenity/releases).
- A 0.12.2 adicionou bulk ban e suporte a polls; a 0.12.1 adicionou APIs de monetização e anexos em posts de fórum — [Releases](https://github.com/serenity-rs/serenity/releases).
- A 0.12.5 adicionou novos tipos de AutoMod para usuários em quarentena e para guild tag em quarentena — [Release 0.12.5](https://github.com/serenity-rs/serenity/releases).
- Webhooks ganharam `?with_components` e `applied_tags` na 0.12.5 — [Release 0.12.5](https://github.com/serenity-rs/serenity/releases).
- A 0.12.0 trocou o sistema de builders por structs com validação em tempo de compilação (campos obrigatórios) — [Release 0.12.0](https://github.com/serenity-rs/serenity/releases).

**twilight**
- `twilight-http-ratelimiting` é um crate dedicado; a 0.18.0 reformulou os spans de requisição para melhor tracing, corrigiu o assert de limite global e melhorou a API de buckets — [Releases](https://github.com/twilight-rs/twilight/releases).
- A 0.18.0 adicionou monetização/subscriptions, consume/get entitlement, bulk ban, embed flags, upload de arquivo tipado, buffers de Form e builders de `InteractionResponse` — [Releases](https://github.com/twilight-rs/twilight/releases).
- A 0.18.0 adicionou flags de configuração de threads de fórum, `total_message_sent`, `app_permissions` no canal resolvido da interação e `attachment_size_limit` — [Releases](https://github.com/twilight-rs/twilight/releases).
- A 0.18.0 adicionou `exclude_deleted` em Get Entitlements e `guild scheduled event recurrence rule` — [Releases](https://github.com/twilight-rs/twilight/releases).
- A 0.18.0 adicionou suporte a "enhanced role styles" e ao feature "Prune Requires Admin" — [Releases](https://github.com/twilight-rs/twilight/releases).

**hikari**
- `RESTApp`/`RESTClientImpl` expõem `max_rate_limit` (padrão 300 s) e `max_retries` (padrão 3, máximo 5); se o rate limit exceder `max_rate_limit`, lança `RateLimitTooLongError` em vez de esperar — [hikari.impl.rest](https://docs.hikari-py.dev/en/stable/reference/hikari/impl/rest/).
- A 2.3.4 trocou o rate limiting para uma janela deslizante para se aproximar do comportamento do Discord e maximizar throughput — [Release 2.3.4](https://github.com/hikari-py/hikari/releases).
- A 2.4.0 passou a rastrear requisições em voo no rate limiting e corrigiu buckets com períodos fixos — [Release 2.4.0](https://github.com/hikari-py/hikari/releases).
- A 2.3.1 adicionou a API de AutoModeração; a 2.4.0 adicionou onboarding (`fetch_guild_onboarding`/`edit_guild_onboarding`) — [Releases](https://github.com/hikari-py/hikari/releases).
- A 2.6.0 adicionou `fetch_entitlement`, `consume_entitlement`, `is_consumed`, tipos de compra única e parâmetros `skus`/`exclude_deleted` — [Release 2.6.0](https://github.com/hikari-py/hikari/releases).
- A 2.6.0 adicionou `bulk_ban_users` (até 200 usuários), `fetch_sticker_pack` e edição de `Application` com event webhooks — [Release 2.6.0](https://github.com/hikari-py/hikari/releases).
- A 2.7.0 adicionou `search_messages` com filtros documentados, `MessageSearchResult` e `SearchNotIndexedError` — [Release 2.7.0](https://github.com/hikari-py/hikari/releases).
- A 2.6.0 adicionou `VoiceChannelStartTimeUpdateEvent`; a 2.7.0 adicionou `VoiceChannelStatusUpdateEvent` e o endpoint de status de canal de voz — [Releases](https://github.com/hikari-py/hikari/releases).
- A 2.6.0 corrigiu a rota de `fetch_poll_voters`, evidência de suporte a polls — [Release 2.6.0](https://github.com/hikari-py/hikari/releases).
- Uploads reutilizam recursos repetidos e evitam anexar arquivos de components/embeds (2.3.2/2.6.0) — [Releases](https://github.com/hikari-py/hikari/releases).

**nyxx**
- O changelog de 2026 adiciona `RoleManager.fetchMemberCounts`, `GuildManager.searchMessages`, status e horários de início de canais de voz, eventos de soundboard e eventos de assinatura — [Changelog](https://pub.dev/packages/nyxx/changelog).
- A entrada de 05/02/2026 adicionou flags para anexos e media items, novos campos de `MemberManager.updateCurrentMember`, filtro de alvo de convite e tipos de audit log — [Changelog](https://pub.dev/packages/nyxx/changelog).
- O nyxx já tinha suporte a polls, premium buttons, onboarding e subscriptions no changelog de 2024; automod já aparecia desde 2022, com builders de ação em 2024 — [Changelog](https://pub.dev/packages/nyxx/changelog).
- O nyxx expõe `HttpHandler.onRateLimit`, `onRequest` e `onResponse` para observabilidade de REST — [Changelog](https://pub.dev/packages/nyxx/changelog).
- O nyxx adicionou retry com backoff para gateway e HTTP em 2022 — [Changelog](https://pub.dev/packages/nyxx/changelog).

### Inferences
- O "state of the art" em REST não é só respeitar 429: é manter um mapa de buckets por rota+parâmetro maior, separar rotas burst (interações/webhooks) de sequenciais e expor métricas/eventos para o operador.
- Bibliotecas que tratam rate limit como detalhe interno (discord.py, discord.js) são mais simples de usar; bibliotecas que expõem o bucket (twilight, hikari, nyxx) são melhores para operação em escala.
- Onboarding e soundboard são os recursos que mais revelam defasagem: discord.py, discord.js, hikari e nyxx já cobrem; serenity cobre soundboard mas não encontrei onboarding; twilight cobre som via API, mas o foco é baixo nível.

### Gaps
- Não encontrei documentação oficial sobre onboarding no serenity, twilight ou discord.js; não posso afirmar cobertura.
- Não encontrei fonte oficial sobre `max_ratelimit_timeout` ou política de retry do discord.py além do README; os detalhes internos não estão documentados na página de changelog.
- Não encontrei fonte oficial sobre retries/backoff do discord.js além do código de `@discordjs/rest`; o README do pacote não descreve a política.
- Não há números públicos comparando throughput ou taxa de 429 entre bibliotecas.

## 4. Voz: conexão, speaking, OPUS/ffmpeg, criptografia, recebimento e streams de usuários

### Takeaway
Voz é a área mais fragmentada. discord.py e discord.js têm voz integrada, com DAVE e cifras v8; serenity delega para Songbird (com recebimento e jitter buffers, sem ffmpeg); twilight usa Lavalink e suporta DAVE; hikari tem uma abstração de conexão de voz orientada a subprocesso, mas a documentação consultada não cobre recebimento; nyxx não tem voz nativa e usa nyxx_lavalink.

### Cited Findings

**discord.py**
- A v2.7.0 adicionou suporte ao protocolo DAVE para conexões de voz e passou a exigir a dependência `davey`; a v2.7.1 faz `python -m discord --version` mostrar a saída do `davey` — [Changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A v2.6.0 corrigiu problemas de conexão de voz e subiu a versão da voz para 8 — [Changelog v2.6.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A v2.4.0 reescreveu completamente o tratamento de voz e adicionou opções de encoder em `VoiceClient.play()` — [Changelog v2.4.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).
- A instalação de voz é um extra (`discord.py[voice]`) com PyNaCl — [README](https://github.com/Rapptz/discord.py).
- A v2.5.0 adicionou `Member.fetch_voice()` e `SoundboardSoundConverter` — [Changelog v2.5.0](https://discordpy.readthedocs.io/en/stable/whats_new.html).

**discord.js**
- `@discordjs/voice` declara enviar e receber áudio, com a ressalva de que "audio receive is not documented by Discord so stable support is not guaranteed" — [Voice](https://discord.js.org/docs/packages/voice/main).
- A biblioteca lista bibliotecas de criptografia (`sodium-native`, `sodium`, `@stablelib/xchacha20poly1305`, `@noble/ciphers`, `libsodium-wrappers`), DAVE (`@snazzah/davey`, único suportado) e Opus (`@discordjs/opus`, `opusscript`), além de FFmpeg — [Voice](https://discord.js.org/docs/packages/voice/main).
- A 14.27.0 adicionou envio de mensagens de voz — [Releases](https://github.com/discordjs/discord.js/releases).

**serenity / Songbird**
- A voz é um crate separado, Songbird; a 0.4.4 adicionou as cifras v8 baseadas em AES256-GCM e XChaCha20Poly1305, obrigatórias a partir de 2024-11-18 — [Songbird v0.4.4](https://github.com/serenity-rs/songbird/releases).
- A 0.5.0 removeu os modos legados `xsalsa20_poly1305`, `_suffix` e `_lite`, porque o Discord deixou de servi-los — [Songbird v0.5.0](https://github.com/serenity-rs/songbird/releases).
- A 0.4.0 trocou o pipeline para Symphonia, removeu ffmpeg do caminho, adicionou passthrough de Opus para Ogg/WebM/MKV/DCA e passou a fazer reconexão HTTP interna — [Songbird v0.4.0](https://github.com/serenity-rs/songbird/releases).
- A recepção ganhou jitter buffer por usuário, eventos `RtpPacket` e `VoiceTick` a cada 20 ms, e feature `receive` desabilitada por padrão — [Songbird v0.4.0](https://github.com/serenity-rs/songbird/releases).
- O scheduler orientado a deadline permite até 660 chamadas Opus-passthrough por thread em um Ryzen 5700X, segundo o benchmark divulgado pelo projeto — [Songbird v0.4.0](https://github.com/serenity-rs/songbird/releases).
- A 0.4.5 permitiu configurar sample rate e canais de decodificação; a 0.4.6 melhorou o tratamento inicial de voz para recepção — [Songbird releases](https://github.com/serenity-rs/songbird/releases).
- A release 0.6.1 é a mais recente do Songbird — [Songbird releases](https://github.com/serenity-rs/songbird/releases).

**twilight**
- `twilight-lavalink` passou a usar a API v4 do Lavalink na 0.18.0 e adicionou suporte a DAVE (criptografia de voz E2E do Discord) — [Releases](https://github.com/twilight-rs/twilight/releases).
- twilight não tem cliente de voz nativo; a voz é feita via Lavalink — [twilight-lavalink 0.18.0](https://github.com/twilight-rs/twilight/releases).

**hikari**
- `hikari.impl.voice.VoiceComponentImpl` oferece `connect_to`, `disconnect`, `disconnect_all` e mapeia guild ID para conexão ativa; `VoiceConnection.initialize` recebe endpoint, session_id, token e user_id — [VoiceComponentImpl](https://docs.hikari-py.dev/en/stable/reference/hikari/impl/voice/).
- A interface `VoiceConnection` diz explicitamente que voz "will generally be run in a subprocess" e que a implementação pode delegar a decodificadores externos, "such as LavaLink, for example" — [hikari.api.voice](https://docs.hikari-py.dev/en/stable/reference/hikari/api/voice/).
- A documentação consultada não lista modos de criptografia, recebimento de áudio ou streams por usuário — [hikari.api.voice](https://docs.hikari-py.dev/en/stable/reference/hikari/api/voice/).

**nyxx**
- O pacote oficial para voz é `nyxx_lavalink`, descrito como "Support for playing audio in Discord voice channels using nyxx, powered by Lavalink" — [nyxx_lavalink](https://pub.dev/packages/nyxx_lavalink); [nyxx](https://pub.dev/packages/nyxx).
- O changelog do nyxx cita status e horário de início de canais de voz, mas não implementação de cliente de voz — [Changelog](https://pub.dev/packages/nyxx/changelog).

### Inferences
- DAVE virou requisito de primeira linha em 2025-2026: quem não implementou (ou não delegou a Lavalink) fica atrás em conformidade.
- O recebimento de áudio é o recurso mais raro: discord.js o oferece com ressalva de estabilidade; Songbird o oferece com jitter buffer e feature flag; discord.py, hikari e nyxx não documentam recebimento na documentação consultada.
- A remoção de ffmpeg pelo Songbird é uma vantagem operacional (menos CPU/memória), mas troca flexibilidade de codecs por um pipeline in-process.

### Gaps
- Não encontrei fonte oficial sobre recebimento de áudio no discord.py (sinks/streams) nem no hikari.
- Não encontrei menção a DAVE no Songbird/serenity nem no hikari; não posso afirmar suporte.
- Não encontrei documentação oficial do hikari sobre modos de criptografia ou speaking flags.
- Não encontrei fonte oficial sobre "speaking" (op 5) em nenhuma das bibliotecas; é uma camada normalmente escondida pelo cliente de voz.
- Não há números independentes de latência/qualidade de voz; os números do Songbird são do próprio projeto.

## 5. Qualidade: tipagem, testes, documentação, async, observabilidade e resiliência

### Takeaway
Todas as seis têm documentação oficial e modelo assíncrono. A tipagem é mais forte em Rust (serenity/twilight) e TypeScript (discord.js), intermediária em Python (hikari com tipos explícitos; discord.py com anotações) e Dart (nyxx com null safety). Observabilidade é mais explícita em twilight (tracing/spans) e nyxx (streams de request/response/rate limit); resiliência é tratada por retries, resume e reconexão, mas raramente documentada como política formal.

### Cited Findings
- discord.js é TypeScript, publica tipos e se apresenta com "100% coverage of the Discord API"; os pacotes exibem badges de cobertura Codecov — [Docs](https://discord.js.org/docs/packages/discord.js/main); [Builders](https://discord.js.org/docs/packages/builders/main).
- A documentação do discord.js exige Node 24.17+ e oferece pacotes opcionais para compressão (`zlib-sync`) e performance (`bufferutil`) — [Docs](https://discord.js.org/docs/packages/discord.js/main).
- serenity declara MSRV Rust 1.74 e usa o sistema de tipos para validar builders (campos obrigatórios) desde 0.12 — [README](https://github.com/serenity-rs/serenity/blob/current/README.md); [Release 0.12.0](https://github.com/serenity-rs/serenity/releases).
- twilight declara MSRV Rust 1.79, usa `tracing` e reformulou spans de requisição na 0.18.0 para melhor observabilidade — [twilight_gateway](https://api.twilight.rs/twilight_gateway/); [Releases](https://github.com/twilight-rs/twilight/releases).
- hikari expõe tipos explícitos e parâmetros de resiliência (`max_rate_limit`, `max_retries`) na camada REST — [hikari.impl.rest](https://docs.hikari-py.dev/en/stable/reference/hikari/impl/rest/).
- nyxx tem SDK Dart `>=3.1.0 <4.0.0` e dependências de teste `test`, `mocktail` e `nock` no pubspec — [pub.dev API](https://pub.dev/api/packages/nyxx).
- nyxx expõe `done` futures para `Nyxx`, `HttpHandler`, `Gateway` e `Shard`, permitindo acompanhar shutdown e erros — [Changelog](https://pub.dev/packages/nyxx/changelog).
- nyxx expõe `onRateLimit`, `onRequest` e `onResponse` para observabilidade — [Changelog](https://pub.dev/packages/nyxx/changelog).
- discord.py descreve-se como "modern, easy to use, feature-rich, and async ready", com rate limit handling e otimização de memória/velocidade — [README](https://github.com/Rapptz/discord.py).
- hikari declara suporte a Python 3.15 e removeu Python 3.10 na 2.7.0 — [Release 2.7.0](https://github.com/hikari-py/hikari/releases).
- O projeto twilight publica badge de cobertura Codecov nos crates — [twilight_cache_inmemory](https://api.twilight.rs/twilight_cache_inmemory/).
- Songbird divulga benchmark próprio de 660 chamadas por thread, mas não há comparação independente — [Songbird v0.4.0](https://github.com/serenity-rs/songbird/releases).

### Inferences
- Qualidade de tipagem não é comparável diretamente entre linguagens; o critério útil é "o tipo impede um payload inválido?". Rust e TypeScript chegam mais perto disso; Python depende de anotações e validação em runtime.
- Observabilidade de primeira classe ainda é diferencial: a maioria oferece logging, mas poucas expõem spans/métricas de rate limit e latência de shard de forma estruturada.
- Resiliência é tratada caso a caso (resume, retry, reconexão, backoff), sem uma política pública uniforme; isso dificulta comparar "qualidade" entre bibliotecas.

### Gaps
- Não encontrei números de cobertura de testes para discord.py, serenity, hikari ou nyxx; só há badges para discord.js e twilight.
- Não encontrei política formal de backpressure ou de limite de concorrência de handlers em nenhuma das bibliotecas.
- Não encontrei documentação oficial sobre métricas embutidas (Prometheus/OpenTelemetry) em nenhuma delas; observabilidade parece ser via logging/tracing do ecossistema.
- Não encontrei benchmarking independente de throughput/latência para nenhuma das bibliotecas.
