# Escolhe Aí 2.0: metadados da loja (pt-BR)

Proposta do Anexo A e do Anexo B do functional-spec da unidade u7-launch. A pessoa revisa e cola na App Store Connect. Nada aqui foi enviado. A seção de acessibilidade da descrição fica de fora até a matriz do `verification-log.md` ter todos os itens em `pass`.

Limites conferidos: nome 10/30, subtítulo 29/30, texto promocional 111/170, palavras-chave 91/100.

## Nome

Escolhe Aí

## Subtítulo

Sorteie onde comer, sem drama

## Texto promocional

Cansou do "onde a gente come?" Marque distância e vontades, toque em Sortear e siga com a rota aberta no Mapas.

## Palavras-chave

restaurante,sortear,roleta,almoço,jantar,decidir,casal,comida,lugares,visitas,bar,café,rolê

## Descrição

Onde a gente come hoje? O Escolhe Aí decide em poucos toques.

Marque até onde você quer ir, com quem vai e o que está com vontade. O app mostra quantos lugares batem e sorteia um. Aí é só tocar em "Bora": a rota abre no Mapas.

COMO FUNCIONA
• Sua lista ou perto de você: sorteie entre os lugares que você guardou ou os que estão por perto.
• Vontades: inclua ou evite cozinhas, como Japonesa, Italiana, Hambúrguer ou Brunch e Padaria.
• A dois: cada pessoa marca as suas vontades e vetos no mesmo celular, e o app acha o que serve para as duas pessoas.
• Sortear de novo ou "Não hoje", com limite, para não ficar girando.
• Depois da refeição, registre a visita: nota, se voltaria, se combinou com o que vocês queriam, foto e comentário.
• O sorteio aprende com o que você registra: lugar que você não voltaria não sai, e lugar de nota alta sai mais.
• Quero ir: guarde lugares para sortear depois.
• Backup: exporte e importe seus lugares e visitas.

PRIVACIDADE
Sem conta, sem anúncios, sem rastreamento. Seus lugares e visitas ficam no seu iPhone. A localização serve só para calcular distância e tempo.

QUEM USAVA A VERSÃO 1
A versão 2 começa vazia. Seus dados antigos continuam no aparelho, mas só aparecem por um backup. Abra o app e faça o backup antes de atualizar. Depois, em Ajustes > Backup > Importar backup, escolha Substituir ou Mesclar.

## Novidades da versão

Escolhe Aí 2.0: o mesmo sorteio, agora com nome e cara novos.

• Novo visual, claro e escuro, com um letreiro que risca os lugares até sobrar um.
• Distância, companhia e vontades na mesma tela: sorteie em até 3 toques.
• Modo A dois: cada pessoa marca as suas vontades e vetos, e o app combina.
• "Bora" abre a rota no Mapas e lembra você de registrar a visita depois.
• Registro de visita mais rápido; o sorteio aprende com ele.
• Quero ir: guarde lugares para sortear depois.
• Lugares: adicione, edite e veja o histórico de cada um.
• Backup completo e importação do backup da versão 1.
• Texto maior, VoiceOver e Reduzir movimento.

IMPORTANTE para quem usa a versão 1: a 2.0 começa vazia. Seus dados antigos continuam no aparelho, mas só aparecem por um backup. Abra o app e faça o backup antes de atualizar. Depois, em Ajustes > Backup > Importar backup, escolha Substituir ou Mesclar.

## Nota para a revisão

Classificação etária 4+. Categoria Comida e bebida. Idioma principal Português (Brasil).

O app usa a localização só ao abrir, para filtrar por distância. As notificações são locais (um lembrete 2 h depois do "Bora"). O Mapas é aberto por link da Apple. Não há servidor: sem conta de nenhum tipo. A versão 2 recomeça sem os dados da versão 1, que a pessoa traz por backup.

Exceções de transporte do Info.plist, todas usadas só por páginas de lugares que a pessoa abre no navegador interno:

- `NSAllowsArbitraryLoads` fica em falso. `NSAllowsArbitraryLoadsInWebContent` fica em verdadeiro, só para o conteúdo web.
- `ifood.com.br`, `tripadvisor.com` e `tripadvisor.com.br` têm exceção de HTTP, com subdomínios.

## Legendas das capturas

1. Marque, sorteie, vá. (Sortear)
2. Um por um, até sobrar um. (Sorteando)
3. Bora: a rota já abre no Mapas. (Resultado)
4. Conte como foi em segundos. (Registrar)
5. Em dupla, sem briga. (A dois)

## Respostas de privacidade

Coleta de dados: nenhum dado coletado. Sem rastreamento. URL da política de privacidade e URL de suporte: a pessoa define (aberto no `verification-log.md`).

## Recursos de acessibilidade a declarar, só se verificados

VoiceOver, Texto maior, Interface escura, Diferenciar sem cor, Contraste suficiente, Reduzir movimento. Nenhum foi declarado ainda.

## Liberação

Recomendação: liberação em fases, depois do TestFlight.
