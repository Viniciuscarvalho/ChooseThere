# PROMPT / PRD — Escolhe Aí v2 ("anti AI-slop")

> Cole este documento inteiro no agente de código. Ele é o PRD e o prompt ao mesmo tempo.
> Itens marcados **[SUPOSIÇÃO]** não foram confirmados com o dono do produto e devem ser validados antes de implementar.

---

## 0. Papel e regras para o agente

Você é um engenheiro iOS sênior com olho de designer de produto. Vai evoluir o app **Escolhe Aí** (iOS, já publicado na App Store, v1.4) para uma v2 que pareça feita por uma pessoa com gosto e opinião, e não por um gerador de telas.

Regras de trabalho:
1. Antes de criar qualquer tela, consulte referências reais no **Uizze** (biblioteca de design packs de apps reais; tem integração "Connect" para agentes). Se você tiver o Uizze conectado, busque o pack antes de desenhar; se não tiver, use as referências descritas na seção 5. **[SUPOSIÇÃO]** o acesso completo ao Uizze (packs com todas as telas) exige plano pago.
2. Cada decisão visual precisa de um motivo escrito no PR (uma linha basta: "cards com foto real porque a decisão de comer é visual; ref. OpenTable pack").
3. Não invente dados. Restaurante sem foto real não ganha foto falsa nem ilustração genérica.
4. Trabalhe em fatias verticais pequenas (seção 8), uma por PR, cada uma com os critérios de aceite da seção 9 verificados.
5. Tudo em **português do Brasil**: UI, tags, mensagens de erro, metadados da App Store.
6. Mantenha a promessa de privacidade da v1: **nenhum dado coletado**. Tudo local (ou iCloud do próprio usuário).

---

## 1. Contexto do produto

**O que é:** app para quem trava na hora de decidir onde comer em São Paulo. O usuário escolhe o que quer (e o que quer evitar), o app sorteia um lugar, e depois o usuário registra como foi a visita.

**O que a v1 (1.4) já faz** (fonte: página da App Store, nov/2026):
- Seleção de tags/categorias ("Hoje estamos a fim de…") com tags de inclusão e exclusão.
- Duas fontes: **Minha Lista** (base local de ~195 lugares em SP) e **Perto de mim** (Apple Maps, raio até 10 km).
- Sorteio com até **3 re-sorteios** ("E o escolhido é…"), botão "Ver no mapa".
- Lista de restaurantes com busca e filtro por categoria.
- Avaliação pós-visita: nota em estrelas, "Foi match pro gosto dela?", "Voltaria?", tags rápidas (Voltaria, Bom custo-benefício, Ambiente agradável, Atendimento excelente, Comida incrível, Demorou, Decepcionante), comentário opcional.
- Adicionar, editar e remover restaurantes; "identidade visual própria" para restaurante sem foto.
- iOS 18.6+, iPhone apenas, 6,2 MB, sem coleta de dados.

**Para quem [SUPOSIÇÃO]:** paulistanos de 22 a 40 anos, que comem fora várias vezes por semana, muitas vezes em dupla (casal/amigos), e que gastam mais tempo decidindo do que gostariam.

**Job to be done:** "Quando a gente não sabe onde comer, me dá uma resposta confiável em menos de 30 segundos, que respeite o que eu gosto e o que eu já sei que não quero, e me ajude a lembrar dos lugares que valeram a pena."

---

## 2. Problemas da v1 (diagnóstico)

Observados na página da App Store e nas capturas de tela:

| # | Problema | Evidência | Impacto |
|---|---|---|---|
| P1 | **Identidade inconsistente.** O app se chama "Escolhe aí", "EscolheAi" e "ChooseThere" no mesmo texto; idioma listado como Inglês. | Descrição termina com "o ChooseThere resolve"; ficha "Idioma: EN". | Parece app genérico/traduzido; perde confiança e busca na loja. |
| P2 | **Tags misturando inglês e português** (Arab, Asian, Bakery, Breakfast, Fine-Dining, Pet-Friendly ao lado de Boteco, Brasileira, Nordestino). | Captura "Selecione a categoria que busca". As notas da 1.4 dizem que já foi corrigido. **[SUPOSIÇÃO]** as capturas da loja estão desatualizadas. | Atualizar capturas; garantir 100% PT. |
| P3 | **Muro de chips.** ~40 tags com o mesmo peso visual, sem agrupamento nem hierarquia. | Mesma captura. | Escolher vira tarefa; contradiz a promessa "sem perder tempo". |
| P4 | **Estética "AI-slop".** Cada captura tem um gradiente pastel de cor diferente, stickers 3D genéricos (coração, joinha, cupcake), cards brancos arredondados com sombra suave, CTA laranja sem relação com o resto. | Todas as capturas. | Indistinguível de centenas de apps; não comunica comida nem São Paulo. |
| P5 | **Revelação do sorteio sem emoção.** Um card com ícone de check e o nome do restaurante ("Preto Cozinha") no meio de uma tela vazia. | Captura "Mude até 3 vezes o sorteio". | O momento central do produto não tem tensão, contexto (foto, distância, preço) nem motivo para confiar no resultado. |
| P6 | **Restaurante sem foto vira placeholder.** Lista mostra card com ícone de talher em fundo cinza. A 1.4 trocou por "identidade visual própria". | Captura "Veja a listagem de restaurantes". | Placeholder gerado é exatamente o tipo de conteúdo que denuncia AI-slop. |
| P7 | **Linguagem com gênero fixo:** "Foi match pro gosto dela?". | Captura da avaliação. | Exclui parte dos usuários; soa como feature interna que vazou. |
| P8 | **Avaliação desconectada do sorteio.** Registrar a visita não melhora sorteios futuros de forma visível. | Fluxo inferido pelas telas. **[SUPOSIÇÃO]** | O usuário não sente retorno por registrar. |
| P9 | **Acessibilidade não declarada** na App Store. | Seção "Acessibilidade" vazia. | Risco de VoiceOver/Dynamic Type quebrados; perda de selo de qualidade. |
| P10 | **Prova social mínima** (1 avaliação). | Ficha da loja. | Não é problema de produto, mas a v2 precisa de um pedido de avaliação no momento certo. |

---

## 3. Princípios anti AI-slop (obrigatórios)

Use estes princípios como checklist de revisão em todo PR de UI.

1. **Conteúdo real antes de decoração.** A tela principal mostra comida, lugares e decisões do usuário. Proibido: gradientes de fundo decorativos, blobs, stickers 3D, emojis como ícone de seção, ilustrações de "pessoa feliz comendo".
2. **Uma paleta, um acento.** Uma cor de acento só, usada para a ação principal e o estado "sorteado". Sem arco-íris por tela. (Ref.: Wolt usa quase-preto + um azul; OpenTable usa navy + um vermelho.)
3. **Identidade local.** O app é de São Paulo e deve parecer de São Paulo: vocabulário paulistano ("rolê", "PF", "boteco", "comer um pastel na feira"), bairros como dado de primeira classe (Pinheiros, Liberdade, Bixiga, Mooca), horários reais da cidade (almoço executivo, happy hour, madrugada). Nada de copy genérica tipo "Descubra experiências gastronômicas incríveis".
4. **Hierarquia tipográfica de verdade.** Uma família (SF Pro ou uma serifada editorial para títulos, **[SUPOSIÇÃO]** a escolher com o dono), no máximo 4 tamanhos, pesos com intenção. Títulos curtos e com voz ("Hoje é dia de quê?"), não descritivos.
5. **Densidade honesta.** Pode ter informação na tela. Cards de restaurante mostram bairro, distância, faixa de preço, se está aberto agora e a nota pessoal do usuário. Espaço em branco serve para agrupar, não para preencher.
6. **Sem placeholder inventado.** Sem foto real: mostrar um bloco tipográfico (nome do lugar grande, bairro e tipo de cozinha) na cor neutra do sistema. Nunca ilustração gerada, nunca padrão abstrato "único".
7. **Microcopy com opinião e sem clichê.** Proibido: "incrível", "experiência", "jornada", "✨", "Vamos lá!", "Ops! Algo deu errado". Erros dizem o que aconteceu e o que fazer ("Sem internet. Sorteando só na sua lista.").
8. **Movimento com função.** Animação só onde dá significado (o sorteio, a confirmação). Respeitar "Reduzir movimento".
9. **Componentes nativos quando o nativo resolve.** Sheets, menus, segmented controls, Map, haptics do iOS. Customizar só onde o produto ganha identidade (sorteio e card de restaurante).
10. **Cada tela passa no "teste do print sem logo":** se você tirar o nome do app de uma captura, ainda dá para saber que é o Escolhe Aí? Se não, refaça.

---

## 4. Direção visual proposta

**[SUPOSIÇÃO]** direção inicial para validar com o dono; o agente deve apresentar 2 variações lado a lado antes de aplicar em todo o app.

- **Base:** modo claro com fundo off-white quente (papel de cardápio) e modo escuro com quase-preto azulado; ambos completos desde o início.
- **Acento único:** um tom de comida/cidade, por exemplo vermelho-tomate ou amarelo-mostarda de placa de boteco. Escolher um; o laranja atual da v1 só fica se a variação vencer no teste de contraste e no "teste do print".
- **Cards de restaurante:** foto real ocupando a largura (quando existir), nome em peso forte, linha de metadados (bairro · distância · $$ · aberto até 23h), chips de tags no máximo 3.
- **Ícones:** SF Symbols, um único peso. Ícone do app redesenhado sem o pin genérico com coração. **[SUPOSIÇÃO]**
- **Tokens:** definir em código (cores, tipografia, espaçamento em múltiplos de 4, raios em 2 tamanhos) e proibir valores soltos em views.

---

## 5. Uizze como fonte de melhoria contínua

### 5.1 Packs a usar agora (consultados em nov/2026)

| Pack Uizze | O que copiar como padrão (não o visual literal) | Onde aplicar |
|---|---|---|
| **OpenTable (iOS, Food & Drink)** — paleta #121721, #C64247, #E7E5D9 | Saudação contextual ("Good morning") + chips de contexto (pessoas, local) no topo; trilhos horizontais por intenção ("Para jantar hoje", "Premiados", "Top da semana"); fotos reais dominando o card; seleção de horário em chips; detalhe com hero de foto e avaliação. | Home, Detalhe do restaurante |
| **Wolt (iOS, Food & Drink)** — quase-preto #060711 + acento #82CAED | Linha de categorias com **foto real** em vez de chips de texto; carrossel hero; trilhos "Mais rápido"/"Perto de você"; detalhe de item em sheet com opções em lista. | Seleção de vontade, sheets |
| **Apple Maps (iOS, Navigation)** | Galeria de fotos em mosaico com filtro segmentado (Pratos / Ambiente / Todas) e atribuição da foto ("de um visitante"). | Fotos do restaurante e fotos das visitas do usuário |
| **Duolingo** (disponível no Uizze) | Sequência e progresso diário sem infantilizar; celebração curta após uma ação. | Diário de visitas e conquistas (P2) |
| **Airbnb** (disponível no Uizze) | Listas salvas/wishlists com capa; filtros em sheet com contador de resultados. | "Quero ir" e filtros |

### 5.2 Rotina de melhoria contínua (para o agente seguir em todo ciclo)
1. Antes de desenhar uma tela, buscar no Uizze por categoria (Food & Drink, Navigation, Lifestyle) e pelo padrão ("onboarding", "filters", "empty state", "rating").
2. Registrar no PR: pack consultado, tela de referência, o padrão extraído e o que foi **adaptado** (nunca copiar logo, ícone, texto ou layout pixel a pixel).
3. Manter um arquivo `design/references.md` no repositório com: data, pack, padrão, tela do Escolhe Aí onde foi aplicado.
4. A cada release, revisar 3 packs novos da categoria Food & Drink (ordenar por "Newest") e abrir no máximo 2 issues de melhoria.

---

## 6. Melhorias priorizadas

Prioridade: **P0** = obrigatório para a v2; **P1** = entra na v2 se couber; **P2** = próximo ciclo.

### P0 — Identidade e fundação
- **F1. Nome e idioma únicos.** "Escolhe Aí" em todo lugar (app, loja, política de privacidade, bundle display name). Idioma principal pt-BR na App Store Connect. Remover "ChooseThere" de todo texto visível.
- **F2. Design system em tokens** (seção 4) aplicado a todas as telas existentes. Remover todos os gradientes decorativos, stickers e cores por tela.
- **F3. Acessibilidade:** Dynamic Type até AX5 sem cortes, VoiceOver com rótulos em português em todos os controles (inclusive estrelas e chips), contraste AA, "Reduzir movimento" respeitado. Declarar na App Store.
- **F4. Linguagem neutra:** "Foi match pro gosto dela?" vira "Combinou com o que vocês queriam?" ou equivalente **[SUPOSIÇÃO de copy]**.

### P0 — Fluxo principal (escolher → sortear → ir)
- **F5. "Hoje é dia de quê?" em 3 toques.** Substituir o muro de chips por:
  - Linha de **vontades** com foto real (ex.: Japonês, Pizza, Boteco, PF, Árabe, Doce) — no máximo 8 visíveis + "Mais".
  - Chips de **contexto** acima: Agora/Almoço/Jantar, A pé/Até 3 km/Até 10 km, $ a $$$$, Sozinho/A dois/Grupo.
  - "Evitar" como toque longo ou segundo estado do chip (incluir → evitar → neutro), com estado visual claro e rótulo para VoiceOver.
  - Contador ao vivo: "42 lugares batem com isso".
- **F6. Sorteio com tensão e contexto.** Animação curta (≤ 2 s) passando pelos candidatos reais (nome + foto), parando com haptic. Resultado mostra: foto, nome, bairro, distância e tempo a pé/de carro, $$, aberto agora/fecha às X, **por que foi sorteado** ("Porque você pediu japonês, até 3 km, e deu nota 5 da última vez"). Ações: **Bora** (abre rota no Apple Maps), **Sortear de novo** (mostra quantos restam), **Não hoje** (remove da rodada).
- **F7. Re-sorteio honesto.** Manter o limite de 3 (é parte da graça), mas com opção "Me mostra as 3 opções lado a lado" depois do limite, em vez de bloquear.
- **F8. Fonte transparente.** Mostrar se o resultado veio de "Sua lista" ou "Apple Maps". Sem internet: sortear só da lista local, com aviso de uma linha.

### P0 — Registro de visitas
- **F9. Check-in rápido.** Depois de tocar em "Bora", agendar lembrete local ~2 h depois: "Como foi no Preto Cozinha?". Avaliação em 1 tela: nota (1–5), "Voltaria?" (sim/talvez/não), tags rápidas, foto opcional da galeria, comentário opcional. Salvar em menos de 10 s.
- **F10. O registro muda o sorteio.** Lugar com "não voltaria" sai do sorteio por padrão; nota alta aumenta o peso; tags "Demorou"/"Decepcionante" aparecem como aviso no card. O motivo aparece no "por que foi sorteado".

### P1 — Valor recorrente
- **F11. Lista "Quero ir"** (wishlist) separada dos visitados; dá para sortear só dela.
- **F12. Detalhe do restaurante** no padrão OpenTable/Apple Maps: hero de foto, metadados, mapa pequeno, suas visitas em linha do tempo, galeria das suas fotos.
- **F13. Modo a dois.** Cada pessoa marca vontades e vetos no mesmo aparelho (passa o celular) e o sorteio usa a interseção. **[SUPOSIÇÃO]** é o uso mais comum; validar antes.
- **F14. Pedido de avaliação na loja** (SKStoreReviewController) só após a 3ª visita registrada com nota ≥ 4.
- **F15. Atualizar capturas da App Store** com a nova identidade, em português, mostrando conteúdo real (sem gradiente pastel nem sticker).

### P2 — Próximo ciclo
- **F16. Diário/mapa pessoal:** mapa com os lugares visitados, filtros por bairro e nota, resumo do mês ("4 lugares novos, 2 em Pinheiros").
- **F17. Widget e App Intent:** "Sortear almoço" pela tela inicial ou Siri.
- **F18. Backup no iCloud** (CloudKit privado) mantendo "nenhum dado coletado".
- **F19. Compartilhar o sorteio** como imagem/link para o grupo ("Hoje é Preto Cozinha, 19h?").

---

## 7. Fora de escopo
- Delivery, reservas e pagamentos.
- Conta/login e backend próprio.
- Recomendação por IA/LLM. O "por que foi sorteado" é regra determinística, não modelo.
- Android e web.

---

## 8. Ordem de entrega sugerida (fatias)

1. Tokens + correção de nome/idioma + remoção de decoração (F1, F2, F4).
2. Acessibilidade base (F3).
3. Nova tela de escolha (F5) + contador.
4. Novo sorteio e resultado (F6, F7, F8).
5. Check-in e influência no sorteio (F9, F10).
6. P1 em ordem: F12, F11, F14, F15, F13.

---

## 9. Critérios de aceite

**Gerais (todo PR de UI)**
- [ ] Nenhuma string em inglês visível ao usuário (checar com o idioma do aparelho em pt-BR e en).
- [ ] Nenhuma cor, fonte ou espaçamento fora dos tokens.
- [ ] Passa nos 10 princípios da seção 3; PR lista o pack Uizze consultado e o padrão adaptado.
- [ ] Funciona em modo claro e escuro, Dynamic Type AX5 e VoiceOver (todos os controles com rótulo em pt-BR).
- [ ] Capturas antes/depois anexadas ao PR.

**F1** — Buscar "ChooseThere" no projeto e nos metadados retorna zero resultados visíveis ao usuário; idioma principal da loja é Português (Brasil).

**F5** — Do app aberto até o sorteio iniciado: no máximo 3 toques no caminho comum. O contador de lugares atualiza em menos de 100 ms ao mudar um chip. Chip "evitar" é distinguível sem depender só de cor.

**F6** — Animação dura no máximo 2 s e é substituída por transição simples com "Reduzir movimento". O resultado sempre mostra distância, faixa de preço, status aberto/fechado (quando a fonte tiver o dado) e a frase "por que foi sorteado". "Bora" abre o Apple Maps com rota para o endereço correto.

**F7** — Após 3 re-sorteios, o botão vira "Ver as 3 opções" e mostra os 3 sorteados para escolha manual.

**F8** — Em modo avião, o sorteio funciona com a lista local e exibe uma única linha de aviso; nenhum alerta modal.

**F9** — Notificação local chega no horário configurado (padrão 2 h) apenas se o usuário permitiu notificações; registro completo em uma tela, salvo localmente, editável depois.

**F10** — Lugar marcado "não voltaria" não aparece em 100 sorteios seguidos com filtros que o incluiriam (teste automatizado). Lugar com nota 5 aparece com frequência maior que lugar com nota 3 em simulação de 1.000 sorteios.

**F3** — Auditoria do Accessibility Inspector sem avisos nas telas principais; App Store declara VoiceOver, Dynamic Type, Modo Escuro e Contraste suficiente.

---

## 10. Métricas de sucesso [SUPOSIÇÃO: medir localmente, sem coletar dados]

Como o app não coleta dados, medir por teste com 5–8 usuários e por métricas agregadas da App Store:
- Tempo médio do app aberto até "Bora": < 30 s.
- % de sorteios que terminam em "Bora" sem esgotar os re-sorteios: > 60%.
- % de "Bora" que viram visita registrada: > 30%.
- Nota na App Store ≥ 4,5 com ≥ 20 avaliações em 3 meses após a v2.

---

## 11. Perguntas em aberto (validar com o dono)
1. Qual stack da v1 (SwiftUI? persistência com SwiftData/Core Data?) e o repositório.
2. De onde vêm as fotos dos 195 lugares da base local e qual a licença de uso.
3. O uso principal é sozinho ou a dois? (define a prioridade da F13)
4. Direção de acento e tipografia: aprovar uma das 2 variações da seção 4.
5. Há plano de expandir para outras cidades? (afeta o "identidade local" do princípio 3)
