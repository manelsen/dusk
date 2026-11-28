# Dusk mapeia a API, mas não entrega bots

O Dusk está bem onde muitos wrappers novos tropeçam: cobertura REST ampla, com 241 rotas, 20 intents, 54 classes de evento, 46 atalhos de Dispatcher e rate limit por bucket sobre uma base modular e com suíte própria. Está atrás em tudo o que converte essa cobertura em um bot utilizável: não há upload multipart, não há sharding nem compressão de gateway, as interações param nos builders e a voz não envia `SPEAKING`, não recebe áudio e não implementa DAVE. Na prática, é um cliente de API competente, não um framework de bot comparável a discord.js, discord.py, hikari ou serenity. A distância não está no catálogo de endpoints, e sim na camada de alto nível, nos modelos tipados e na resiliência operacional. Por isso, a prioridade é fechar os bloqueadores de produção antes de adicionar mais rotas.

## Um cliente de API completo, um framework de bot incompleto

O ativo real do Dusk é largura de catálogo. São **241 rotas REST** distribuídas em 11 módulos de endpoint, **20 intents**, **54 classes de evento**, **46 atalhos no Dispatcher**, rate limit por bucket com fila e reset, cache em memória e **49 arquivos de teste com 62 fixtures oficiais**. Isso é mais do que um cliente HTTP com tipagem: é uma base capaz de endereçar quase toda a API v10 sem obrigar o usuário a montar URLs à mão.

O problema é que a largura não se converte em profundidade. Apenas **5 das 241 rotas declaram modelo tipado**; as outras 236 devolvem `Hash` ou `Array` cru. Não há multipart, não há paginação nas listagens principais, não há sharding, não há compressão de gateway e não há DAVE. O Dusk cobre a API o suficiente para um script de leitura, mas não o suficiente para um bot que envia arquivos, lista membros, escala para várias guildas e entra em chamadas de voz modernas.

Em novembro de 2026, o estado da arte não é só "ter slash commands". As referências estáveis — discord.py 2.7.1, discord.js 14.28.1, serenity 0.12.5, twilight 0.18.0, hikari 2.7.0 e nyxx 6.9.1 — já empacotam, em graus diferentes, Components V2, modais ricos, DAVE, monetização e observabilidade como parte do produto ([discord.py](https://pypi.org/project/discord.py/); [discord.js](https://github.com/discordjs/discord.js/releases); [serenity](https://github.com/serenity-rs/serenity/releases); [twilight](https://github.com/twilight-rs/twilight/releases); [hikari](https://github.com/hikari-py/hikari/releases); [nyxx](https://pub.dev/packages/nyxx/changelog)). O Dusk fica numa faixa desconfortável: tem a superfície de um wrapper de baixo nível, mas não a composabilidade de twilight; tem builders de alto nível, mas não o lifecycle de discord.js ou discord.py.

| Área | Recurso | Status no Dusk | Status nos wrappers SOTA | Impacto | Prioridade |
|---|---|---|---|---|---|
| REST | Rate limit por bucket | ✅ fila, reset e reuso de bucket | ✅ bucket, fila e eventos | Alto | P1 |
| REST | Rate limit global | 🟡 mock trata; caminho real não chama `global-wait` | ✅ global + retry/backoff | Alto | P1 |
| REST | Upload multipart | ❌ só JSON | ✅ `FormData`/`payload_json`, 20 MiB | Crítico | P0 |
| REST | Paginação e query | ❌ quase ausente | ✅ iteradores e `fetch_many` | Alto | P0 |
| REST | Retry 5xx/rede e backoff | ❌ | ✅/🟡 varia por biblioteca | Médio | P1 |
| Gateway | Sharding e `max_concurrency` | ❌ Identify sem `shard` | ✅ na maioria; nyxx não confirmado | Alto | P0 |
| Gateway | Compressão zstd/zlib | ❌ | ✅ na maioria: zstd ou zlib | Médio | P1 |
| Gateway | Resume e reconnect | 🟡 | ✅ `resume_gateway_url` e reconexão | Alto | P0 |
| Gateway | Cache de estado | 🟡 4 coleções | ✅ completo e configurável | Alto | P1 |
| Interações | Slash, subcomandos e context menus | 🟡 | ✅ | Alto | P0 |
| Interações | Autocomplete | ❌ só constante | ✅ cidadão de primeira classe | Alto | P0 |
| Interações | Roteamento de componentes/views | ❌ | ✅ views e collectors | Alto | P0 |
| Interações | Components V2 e modais V2 | ❌ | ✅ maioria; ❌ serenity 0.12.5 estável | Alto | P1 |
| Voz | Envio com `SPEAKING` e negociação | 🟡 | ✅ | Crítico | P0 |
| Voz | DAVE/E2EE | ❌ | ✅ discord.py 2.7, discord.js e twilight/Lavalink; não confirmado em Songbird e hikari | Alto | P0 |
| Voz | Recepção, decrypt e jitter | ❌ | ✅ raro: discord.js com ressalva e Songbird | Alto | P0 |
| Modelos/API v10 | Modelos tipados | 🟡 5 de 241 rotas | ✅ objetos completos | Alto | P1 |
| Modelos/API v10 | Fóruns, media e threads | ❌/🟡 | ✅ | Médio | P1 |
| Modelos/API v10 | Monetização: SKU, subscription, entitlements | 🟡 rotas sem modelos e eventos | ✅ nas seis referências | Médio | P1 |
| Modelos/API v10 | Endpoints de 2026: busca, permissões, obfuscação | ❌ | 🟡 parcial e não confirmado na maioria | Médio | P2 |
| Qualidade/ecossistema | Cliente de alto nível/lifecycle | ❌ | ✅ `Client`/`Bot` | Alto | P0 |
| Qualidade/ecossistema | Testes e CI | 🟡 49 arquivos, cobertura rasa | ✅/🟡 suíte e CI; cobertura confirmada só em discord.js e twilight | Alto | P1 |
| Qualidade/ecossistema | Observabilidade | ❌ `note` em erro | 🟡 tracing ou hooks de request | Médio | P2 |
| Qualidade/ecossistema | Documentação e exemplos | 🟡 divergem do código | ✅ documentação oficial | Alto | P0 |

Status SOTA reflete o que as fontes consultadas confirmam; onde a nota não confirma, a célula diz "não confirmado" em vez de presumir suporte.

Além das lacunas estruturais, a superfície de 2026 acrescenta recursos que o Dusk nem modela: webhook events, necessários para `APPLICATION_AUTHORIZED` e `LOBBY_MESSAGE_*` e complementares para `ENTITLEMENT_*`; busca de mensagens em guild; endpoints de permissão por membro e por role; e o comportamento de canal obfuscado ([Webhook Events](https://discord.com/developers/change-log#webhook-events); [Search](https://discord.com/developers/change-log#search-guild-messages-endpoint); [Permissions](https://discord.com/developers/change-log#new-endpoints-for-getting-member-and-role-permissions-for-guilds-and-channels); [Obfuscation](https://discord.com/developers/change-log#channel-obfuscation-is-now-live-for-all-bots)). Nenhum é pré-requisito para um bot básico, mas são exatamente os recursos que separam um wrapper de 2024 de um de 2026.

## Doze lacunas, oito delas bloqueadoras de produção

Os itens abaixo são fatos de código do inventário do Dusk. Quando a consequência é dedução — por exemplo, "o áudio não toca" —, ela está marcada como inferência. P0 significa que o bot não opera de forma confiável ou perde uma função central; P1, paridade competitiva; P2, qualidade e ecossistema. As oito primeiras lacunas são P0; as quatro últimas, P1.

### 1. Upload multipart é o bloqueador mais visível (P0)

A camada REST carrega apenas um Hash em `%.body` (`Route.rakumod:5-8`) e envia JSON (`Client.rakumod:100-102`); o próprio smoke de upload usa `curl` (`smoke/smoke-05-file-upload.raku:18-28`). Isso impede avatares, banners, emojis, stickers, anexos, arquivos de webhook e upload em modal. Os wrappers SOTA montam `FormData`, inferem content-type e anexam `payload_json`, com limite padrão de **20 MiB** desde setembro de 2026 ([Change Log](https://discord.com/developers/change-log#default-file-upload-limit-increase)). Para fechar: encoder multipart no cliente, `files[n]` mais o array `attachments`, reuso de uploads, streaming e validação de tamanho, com testes de contrato para mensagem, webhook e interação.

### 2. A voz não envia `SPEAKING` e usa uma cifra aposentada (P0)

A constante de OP 5 existe (`Gateway.rakumod:13`), mas nunca é enviada; `send-select-protocol` fixa `xsalsa20_poly1305` (`Gateway.rakumod:143-155`), e `play` chama `encrypt-frame` (`Voice/Client.rakumod:83`), embora `xchacha` exista em `Crypto.rakumod:85-112`. A API exige `Speaking` antes de qualquer áudio, e os modos XSalsa foram rejeitados a partir de **18/11/2024**, com `aead_xchacha20_poly1305_rtpsize` obrigatório ([Speaking](https://discord.com/developers/topics/voice-connections#speaking); [Transport Encryption Modes](https://discord.com/developers/topics/voice-connections#transport-encryption-modes)). A consequência — áudio provavelmente inaudível no fluxo `connect().play()` — é inferência a partir do protocolo, não resultado de teste em runtime. Para fechar: enviar OP 5 com SSRC, negociar `@!modes`, integrar xchacha rtpsize e cair para AES-256-GCM quando disponível.

### 3. DAVE/E2EE não existe (P0)

`Crypto.rakumod:6-35` só cobre libsodium xsalsa/xchacha; não há MLS, opcodes 21–31 nem `max_dave_protocol_version` no Identify de voz. discord.py 2.7 passou a exigir `davey`, discord.js suporta `@snazzah/davey` e twilight/Lavalink 0.18 declara DAVE ([discord.py changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html); [discord.js voice](https://discord.js.org/docs/packages/voice/main); [twilight releases](https://github.com/twilight-rs/twilight/releases)). A doc diz que o Discord está migrando as chamadas para E2EE e recomenda implementar quanto antes; não há, na fonte, uma data em que toda chamada de bot rejeite não-DAVE, então "obrigatório em 100% dos casos" é inferência. Para fechar: integrar `libdave`/MLS, tratar prepare/execute transition, epoch e key package, e cifrar frames Opus com AES-128-GCM, tag de 8 bytes e marcador `0xFAFA` ([DAVE Protocol](https://discord.com/developers/topics/voice-connections#end-to-end-encryption-dave-protocol)).

### 4. Recepção de áudio e decrypt estão ausentes (P0)

O UDP só faz `recv` no discovery (`UDP.rakumod:63-68`) e depois apenas `send-frame` (`:89-95`); não há função de decrypt. A API documenta recebimento de todos os usuários por padrão, `Speaking` com `user_id`/`ssrc` e `Media Sink Wants` (op 15) para filtrar ([Media Sink Wants](https://discord.com/developers/topics/voice-connections#media-sink-wants)). Poucos wrappers cobrem: discord.js oferece recepção com ressalva de estabilidade e Songbird tem jitter buffer por usuário; nos demais a documentação consultada não cobre ([discord.js voice](https://discord.js.org/docs/packages/voice/main); [Songbird v0.4.0](https://github.com/serenity-rs/songbird/releases)). Para fechar: mapa SSRC para usuário, decrypt por modo, decode Opus, API de sink (PCM ou arquivo), jitter buffer e op 15.

### 5. O Gateway não escala nem reconecta de forma confiável (P0)

O Identify não envia `shard` nem presença (`Connection.rakumod:167-181`), a URL não pede compressão (`:46`), erro de rede encerra o Supplier (`:122-127`) e o reconnect é chamado de dentro do handler (`:191-197`). A API exige sharding a partir de **2.500 guildas**, `max_concurrency` e `resume_gateway_url`; compressão `zstd-stream` é suportada ([Sharding](https://discord.com/developers/events/gateway#sharding); [Resuming](https://discord.com/developers/events/gateway#resuming)). Para fechar: shard manager com `GET /gateway/bot`, zstd, loop de resume com sessão e sequência, tratamento de close codes e presença inicial.

### 6. As interações param nos builders (P0)

Autocomplete existe só como constante (`Response.rakumod:30`); não há helper de follow-up (só a rota crua em `Webhook.rakumod:145-151`), roteamento de componentes, collector ou calculadora de permissão. O builder de comando não tem `contexts`, `integration_types`, `default_member_permissions` nem i18n, e só aceita um nível de subcomando (`Command.rakumod:52-88`); context menus sempre enviam `description`, o que é inválido (`:80-87`). Os SOTA têm autocomplete de primeira classe, views/collectors, **5 follow-ups** para user apps e `app_permissions` no payload ([Followup Messages](https://discord.com/developers/interactions/receiving-and-responding#followup-messages); [User-Installed Apps GA](https://discord.com/developers/change-log#user-installed-apps-general-availability)). Para fechar: router tipado por tipo de interação, responder de autocomplete, helpers de follow-up e edição da resposta original, sincronização da árvore de comandos, cálculo de permissões (ou uso dos endpoints de 2026) e correção dos context menus.

### 7. Paginação e query strings são quase inexistentes (P0)

As listagens principais não aceitam `limit`/`before`/`after`: mensagens (`Channel.rakumod:104-109`), membros (`Guild.rakumod:213-218`), bans (`:164-169`), audit logs (`:143-148`) e threads arquivadas (`Channel.rakumod:160-179`). O helper `route()` sabe montar query (`Base.rakumod:21-25`), mas só duas rotas o usam, não há URL-encoding e `False` vira a string `"False"`. Os SOTA expõem iteradores assíncronos e `fetch_many`; a API usa snowflakes como cursor ([Snowflake IDs in Pagination](https://discord.com/developers/reference#snowflake-ids-in-pagination)). Para fechar: builder de query com encoding e booleanos minúsculos, parâmetros por rota e iteradores assíncronos para mensagens, membros, bans, audit logs e threads.

### 8. Não há cliente de alto nível nem documentação executável (P0)

O usuário monta `Rest::Client`, `Connection`, `Dispatcher` e `Cache` à mão; o cache só é ligado se chamarem `listen` manualmente (`Cache.rakumod:21`, `101`). Os exemplos oficiais usam `$client.rest`, `$client.dispatcher` e `$client.connect()`, que não existem (`examples/04-slash-commands.raku:37`, `49`, `91`), e a referência de API repete assinaturas inválidas (`docs/API_REFERENCE.md:249-258`, `:505-511`). Os SOTA têm `Client`/`Bot` com login, ready, close, tasks e documentação que executa. Para fechar: facade com lifecycle, `await-ready`, shutdown gracioso, hooks de plugin/cog, configuração de timeout/proxy/base URL, exemplos executáveis e correção da referência.

### 9. Modelos tipados cobrem 2% das rotas (P1)

Apenas **5 de 241 rotas** declaram `target-model`; `Guild` tem 7 campos (`Model/Guild.rakumod:6-12`), `Message` 13 (`Message.rakumod:5-17`), `Channel` 15 (`Model/Channel.rakumod:5-19`), `User` 6 (`Model/User.rakumod:6-11`), `Role` 10 (`Model/Role.rakumod:5-14`) e `Member` 12 (`Model/Member.rakumod:7-18`). A hidratação via `jmap` não valida tipos, não converte snowflakes e descarta `null` (`JSONTraits.rakumod:7-27`); há um bug em que `Component.from-json` perde `custom_id` porque a chave já foi convertida para `custom-id` (`Component.rakumod:23` contra `JSONTraits.rakumod:16-18`). Para fechar: modelos completos por entidade, schema e coercion na borda, uniões por tipo de canal/mensagem, correção do `jmap` e testes de hidratação com as fixtures oficiais.

### 10. O cache é opcional, raso e desconectado (P1)

Só há guilds, channels, users e uma lista de mensagens (`Cache.rakumod:29-32`); o `listen` cobre **7 eventos** (`:101-129`), sem membros, roles, presenças, voice states ou threads, e sem update/delete. Não há reconciliação após `RESUMED`/`GUILD_CREATE` nem TTL. serenity e twilight permitem escolher recursos, TTL e tamanho; a API de 2026 passou a sinalizar `CHANNEL_OBFUSCATED`, que o cache precisa tratar como canal invisível ([serenity cache](https://docs.rs/serenity/latest/serenity/cache/struct.Cache.html); [Channel Obfuscation](https://discord.com/developers/change-log#channel-obfuscation-is-now-live-for-all-bots)). Para fechar: coleções completas, cobertura de eventos, resync no resume, TTL/LRU e tratamento de canal obfuscado.

### 11. Components V2, fóruns e threads ficaram de fora (P1)

Não há builders de V2 (`Component.rakumod:41-123`); `ChannelType` para em `GuildStageVoice` (13), sem `Forum` (15) e `Media` (16) (`Enum.rakumod:17-28`); `Channel` não tem tags (`Model/Channel.rakumod:5-19`); eventos de thread existem (`Events.rakumod:255-274`), mas não estão no Dispatcher (`Dispatcher.rakumod:32-102`). O V2 já está em discord.py, discord.js, hikari e nyxx, com até **40 componentes** e o flag `IS_COMPONENTS_V2`; serenity só tem na branch `next` ([Change Log](https://discord.com/developers/change-log#raised-component-limits); [CreateComponent](https://serenity-rs.github.io/serenity/next/serenity/builder/enum.CreateComponent.html)). Para fechar: builders V2 e flag, modais V2, tipos 15/16, tags de fórum, modelos de thread e entradas no Dispatcher.

### 12. Testes e observabilidade não sustentam a promessa (P1)

A suíte tem 49 arquivos, mas o teste de endpoints só verifica método e path (`t/02-endpoint.t:9-14`); **34 endpoints e 7 modelos não têm teste**, e não há CI. A observabilidade é um `note` no corpo do erro (`Client.rakumod:156`). Os SOTA publicam documentação oficial e, nos casos verificáveis, CI e cobertura publicada; observabilidade explícita aparece em twilight (tracing) e nyxx (`onRequest`/`onResponse`/`onRateLimit`) ([twilight_gateway](https://api.twilight.rs/twilight_gateway/); [nyxx changelog](https://pub.dev/packages/nyxx/changelog)). Para fechar: contract tests a partir das fixtures, CI, logger e métricas estruturadas, e cobertura dos endpoints e modelos hoje descobertos.

## O que a fonte prova e o que é leitura do código

A distinção importa porque o inventário do Dusk é **estático**: nenhum teste foi executado, nenhuma chamada de rede foi feita e nenhum benchmark foi rodado. O relatório afirma o que o código mostra e o que a documentação oficial exige; não afirma que a suíte passa, que a voz falha em produção ou que o Dusk é mais lento que os concorrentes.

| Afirmação confirmada por fonte | Base |
|---|---|
| 241 rotas, 5 com modelo tipado, 54 classes de evento, 46 atalhos, 49 testes, 62 fixtures | Inventário do Dusk, contagens estáticas |
| OP 5 declarado e nunca enviado; caminho de envio usa xsalsa; xchacha não integrado | `Gateway.rakumod:13`, `143-155`; `Voice/Client.rakumod:83` |
| Sem multipart, sem paginação nas listagens principais, sem builders V2 | `Route.rakumod:5-8`; `Client.rakumod:100-102`; `Channel.rakumod:104-109`; `Component.rakumod:41-123` |
| `Speaking` é obrigatório antes do áudio; XSalsa foi rejeitado em 18/11/2024; aead_xchacha é obrigatório | [Speaking](https://discord.com/developers/topics/voice-connections#speaking); [Transport Encryption Modes](https://discord.com/developers/topics/voice-connections#transport-encryption-modes) |
| Sharding é obrigatório a partir de 2.500 guildas; resume usa `resume_gateway_url`; upload padrão é 20 MiB; V2 permite 40 componentes; premium button não gera interação | [Sharding](https://discord.com/developers/events/gateway#sharding); [Resuming](https://discord.com/developers/events/gateway#resuming); [Upload](https://discord.com/developers/change-log#default-file-upload-limit-increase); [Component limits](https://discord.com/developers/change-log#raised-component-limits); [Button Styles](https://discord.com/developers/components/reference#button-button-styles) |
| discord.py 2.7 adicionou DAVE; versões estáveis são discord.py 2.7.1, discord.js 14.28.1, serenity 0.12.5, twilight 0.18.0, hikari 2.7.0 e nyxx 6.9.1 | [discord.py changelog](https://discordpy.readthedocs.io/en/stable/whats_new.html); releases citadas acima |

| Afirmação que é inferência, não fato de fonte | Por que |
|---|---|
| O fluxo atual de voz produz áudio inaudível | Dedução de OP 5 ausente mais cifra rejeitada; não foi testado em runtime |
| DAVE é obrigatório em toda chamada de bot hoje | A doc descreve migração e recomenda implementar; não há data explícita de rejeição total |
| Bots não podem enviar vídeo ou screen share | A conclusão vem da ausência de campos no op 4, não de uma proibição explícita |

| Lacuna de fonte: não confirmado, não afirmado | O que falta |
|---|---|
| discord.js cobre "100% da API" | É claim do fornecedor; não há auditoria independente |
| Modais V2 em discord.js e serenity 0.12.5 estável | As notas não confirmam; `CreateComponent` em `latest` retorna 404 |
| Onboarding em serenity, twilight e discord.js | A fonte não confirma; ausência de menção não prova ausência de recurso |
| Auto-sharding no nyxx | A nota só confirma conexões de shard, não a política de auto-shard |
| Política formal de backpressure em qualquer biblioteca | Nenhuma documentação consultada descreve fila ou limite de concorrência |
| Throughput e latência comparáveis entre bibliotecas | Não há benchmark independente nem medição local |

## Três estágios tiram o Dusk do papel de cliente REST

A ordem abaixo segue dependência, não apenas prioridade. O estágio 1 fecha o loop de um bot de uma guild; o 2 o torna operável em escala e em conformidade; o 3 compra paridade nos recursos que diferenciam um wrapper moderno.

| Estágio | Objetivo | Escopo principal | Esforço qualitativo | Critério de saída |
|---|---|---|---|---|
| 1 | Um bot de uma guild funciona de ponta a ponta | Multipart, cliente de alto nível, paginação/query, router de interações com autocomplete e follow-up, permissões, `SPEAKING` e modo de voz, docs executáveis | Médio-alto, semanas a dois meses | Registrar comando, responder, enviar arquivo, listar membros com paginação e tocar áudio em chamada não-E2EE |
| 2 | Operar em escala e em conformidade | Sharding e `max_concurrency`, zstd, resume/reconnect, cache completo, modelos tipados, DAVE, recepção de áudio, CI e contract tests | Alto, dois a quatro meses | Múltiplos shards, resume sem perder estado, retornos tipados, voz com DAVE e recepção decodificada |
| 3 | Paridade de recursos e ecossistema | Components V2 e modais V2, fóruns/media/threads, monetização, busca/permissões/obfuscação, observabilidade | Alto, três a seis meses, contínuo | Paridade nos recursos de alto valor, não "100% da API" |

O estágio 1 concentra o que dá retorno imediato porque cada item é independente e verificável: um bot consegue nascer, responder e anexar um arquivo. A correção de voz entra aqui porque enviar `SPEAKING` e trocar a cifra é uma mudança localizada, mesmo que DAVE ainda não exista. O estágio 2 é o mais caro em arquitetura: sharding, resume e cache mexem no ciclo de vida inteiro, e os modelos tipados são pré-requisito para permissões e para um cache confiável. DAVE e recepção entram no estágio 2 como trilhas separadas, porque dependem da refatoração de voz do estágio 1 e, no caso de DAVE, de uma biblioteca MLS.

O estágio 3 é onde o Dusk completa a paridade e passa a disputar o nicho de wrapper de baixo nível com tipos fortes. Components V2, fóruns e monetização são os itens de maior visibilidade; busca, permissões e obfuscação são de menor urgência, mas fecham a paridade com discord.py, discord.js, hikari e twilight. O erro estratégico seria continuar adicionando rotas: o Dusk já tem 241, e o que falta é contrato de uso. Se fechar os oito bloqueadores, pode competir como a opção controlável entre twilight e discord.js; se não fechar, continuará sendo um catálogo de endpoints com builders.
