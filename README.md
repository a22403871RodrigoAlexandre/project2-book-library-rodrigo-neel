# Book Tracker

Biblioteca pessoal e registo de leituras, feita em Flutter com Cloud
Firestore. Permite adicionar os livros que tens ou queres ler, acompanhar o
estado de leitura, dar-lhes uma classificação, escrever notas e ver
estatísticas de leitura. Os dados sincronizam em tempo real entre
dispositivos.

**Tema:** Opção 4: Book Library / Reading Tracker
**Autor:** Rodrigo Alexandre (a22403871)

---

## Funcionalidades

| Requisito | Como está implementado |
|---|---|
| **Create** | Formulário Add/Edit com 7 campos (título, autor, páginas, género, estado, rating, notas) e validação no cliente. Uma SnackBar confirma o sucesso. |
| **Read** | O ecrã da lista usa `StreamBuilder` para atualizações em tempo real, com estados de carregamento, vazio e erro. |
| **Update** | O mesmo formulário abre já preenchido. Aparece um diálogo de confirmação antes de gravar. |
| **Delete** | Botão Delete no ecrã de detalhe, com diálogo de confirmação e tratamento de erros. |
| **Filtro** | Chips de estado de leitura (All / Want to read / Reading / Completed), filtrados no Firestore com `where`. |
| **Pesquisa** | Pesquisa por título ou autor (sem distinguir maiúsculas de minúsculas). |
| **Ordenação** | Recently updated, Title A–Z, Author A–Z, Highest rated. |
| **Estatísticas** | Total de livros, páginas lidas, rating médio, género mais frequente, livros por estado e livros alterados recentemente. |
| **API externa (bónus)** | A pesquisa na Open Library preenche automaticamente o título, o autor, as páginas e a capa. |
| **UI responsiva** | A lista passa a grelha em ecrãs largos; os formulários e o detalhe têm largura máxima em tablets. |
| **Tema** | Material 3, uma única cor base, modo claro/escuro automático. |

## Ecrãs

1. **My Library (lista)**: `book_list_screen.dart`
   Todos os livros em cartões com capa, título, autor, etiqueta colorida de
   estado e rating. Tem barra de pesquisa, chips de filtro por estado, menu de
   ordenação e acesso às estatísticas. O botão "Add book" abre o formulário.
   Tocar num livro abre o detalhe.

2. **Add / Edit book (formulário)**: `add_edit_book_screen.dart`
   Um único formulário reutilizado para criar e para editar. Valida os campos
   obrigatórios e o número de páginas, pede confirmação antes de gravar
   alterações, mostra um indicador de carregamento enquanto grava e avisa
   antes de descartar alterações por gravar. Um cartão no topo abre a pesquisa
   na Open Library.

3. **Book details (detalhe)**: `book_detail_screen.dart`
   Toda a informação do livro: capa grande, estado, rating, género, páginas,
   notas e datas de criação/alteração. Tem as ações Edit e Delete. Ouve o
   documento em tempo real, por isso atualiza-se sozinho depois de uma edição
   ou de uma alteração feita noutro dispositivo.

4. **Reading statistics (estatísticas)**: `stats_screen.dart`
   Cartões de resumo, distribuição por estado com barras de progresso e os
   últimos 5 livros alterados.

5. **Search Open Library (pesquisa)**: `book_search_screen.dart`
   Pesquisa por título, autor ou ISBN. Ao escolher um resultado, este volta
   para o formulário.

## Estrutura do projeto

```
lib/
├── main.dart                     # Inicialização do Firebase, Provider, tema
├── models/
│   ├── book.dart                 # Book + ReadingStatus, fromFirestore/toFirestore
│   ├── reading_stats.dart        # Cálculo das estatísticas (Dart puro)
│   └── open_library_book.dart    # Resultado da pesquisa da Open Library, fromJson
├── services/
│   ├── firestore_service.dart    # CRUD no Firestore + mensagens de erro legíveis
│   └── open_library_service.dart # Pedidos HTTP à Open Library
├── providers/
│   └── books_provider.dart       # Estado partilhado: filtro, pesquisa, ordenação, CRUD
├── screens/
│   ├── book_list_screen.dart
│   ├── add_edit_book_screen.dart
│   ├── book_detail_screen.dart
│   ├── stats_screen.dart
│   └── book_search_screen.dart
└── widgets/
    ├── book_card.dart            # Cartão usado na lista
    ├── book_widgets.dart         # Capa, etiqueta de estado, estrelas, mensagens
    └── dialogs.dart              # Diálogos de confirmação e de erro
test/
├── reading_stats_test.dart
└── open_library_service_test.dart
```

## Gestão de estado

- O **Provider (`BooksProvider`)** guarda o estado partilhado entre ecrãs: o
  filtro por estado, o texto da pesquisa, a ordenação e as operações no
  Firestore. A ordenação mantém-se quando se muda de ecrã e se volta.
- O **`setState`** é usado para estado local da UI que só interessa a um
  ecrã: os valores dos campos do formulário, o rating a ser escolhido, os
  indicadores de "a gravar"/"a apagar" e os resultados da pesquisa na Open
  Library.
- **Os recursos são libertados:** todos os `TextEditingController` são
  libertados com `dispose()`, e o cliente HTTP da Open Library é fechado
  quando o ecrã é fechado. Os streams são criados uma única vez (no
  `initState` ou no provider) e não no `build`, para não reiniciarem a cada
  rebuild.

## Firestore

**Coleção:** `books`

| Campo | Tipo | Notas |
|---|---|---|
| `title` | string | obrigatório |
| `author` | string | obrigatório |
| `genre` | string | um de uma lista fixa |
| `pages` | number | > 0 |
| `status` | string | `want_to_read`, `reading`, `completed` |
| `rating` | number | 0 = sem rating, 1–5 |
| `notes` | string | opcional |
| `coverUrl` | string / null | vem da Open Library |
| `createdAt` | timestamp | |
| `updatedAt` | timestamp | |

**Queries usadas:**
- `orderBy('updatedAt', descending: true)`: lista principal.
- `where('status', isEqualTo: …)` + `orderBy('updatedAt')`: filtro por estado.
- `orderBy('updatedAt') + limit(5)`: livros alterados recentemente, no ecrã de estatísticas.
- `doc(id).snapshots()`: ecrã de detalhe em tempo real.

**Porque é que a pesquisa e a ordenação são feitas na app:** o Firestore não
consegue pesquisar texto "contido" num campo. A ordenação de texto no
Firestore também distingue maiúsculas de minúsculas ("Zebra" aparece antes de
"apple"), e cada combinação de filtro + ordenação precisaria do seu próprio
índice composto. Para uma biblioteca pessoal deste tamanho, ordenar na app é
instantâneo e mais simples.

**Índice composto necessário:** coleção `books`, campos `status` (ascendente)
+ `updatedAt` (descendente). Da primeira vez que se usa um filtro por estado,
o Firestore mostra na consola de debug um link que cria o índice
automaticamente.

## Tratamento de erros

- **Erros do Firestore** (`permission-denied`, `unavailable`, `not-found`,
  índice em falta, …) são convertidos em mensagens fáceis de perceber em
  `FirestoreService.friendlyError`. Os detalhes técnicos ficam na consola de
  debug.
- **Sem internet:** o Firestore guarda as escritas localmente, mas sem ligação
  o `await` nunca termina. Por isso as escritas têm um timeout de 10 segundos;
  depois disso o utilizador é avisado de que a alteração ficou guardada no
  dispositivo e será sincronizada mais tarde.
- **Validação:** campos obrigatórios e verificação de números, com mensagens
  por baixo de cada campo.
- **Estados de carregamento e vazios** em todos os ecrãs que carregam dados.
- **Diálogos de confirmação** antes de gravar edições, apagar e descartar
  alterações por gravar.

## API externa: Open Library

**Endpoint:** `https://openlibrary.org/search.json?q=<pesquisa>&fields=…&limit=15`
**Capas:** `https://covers.openlibrary.org/b/id/<cover_i>-M.jpg`

**Porquê a Open Library:** é gratuita, não precisa de chave de API
e tem um catálogo enorme com capas. Basta escrever um título e escolher um
resultado para preencher o título, o autor, as páginas e a capa. Assim
adicionar um livro é muito mais rápido, e a biblioteca fica com melhor aspeto
do que só com ícones genéricos.

Só são pedidos os cinco campos que a app usa (parâmetro `fields=`), por isso a
resposta é pequena. Falhas de rede, timeouts, erros HTTP e JSON inválido
mostram cada um uma mensagem clara com um botão "Try again".

## Como correr o projeto

Requisitos: Flutter (Dart SDK ^3.13), um dispositivo ou emulador Android e
um projeto Firebase com o Cloud Firestore ativo.

```bash
flutter pub get
flutter run
```

O Firebase está configurado para **Android** (`lib/firebase_options.dart`,
`android/app/google-services.json`). Para usar outro projeto Firebase, corre
`flutterfire configure`.

As regras de segurança do Firestore têm de permitir leitura e escrita na
coleção `books`. Por exemplo, durante o desenvolvimento:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /books/{bookId} {
      allow read, write: if true;
    }
  }
}
```

> Estas regras são abertas e servem apenas para desenvolvimento e avaliação.

## Testes

```bash
flutter test
```

- `reading_stats_test.dart`: cálculo das estatísticas (contagens, páginas
  lidas, rating médio sem contar livros sem rating, género mais frequente).
- `open_library_service_test.dart`: leitura das respostas e tratamento de
  erros, com um cliente HTTP simulado (não precisa de rede).

## Dependências

| Pacote | Utilização |
|---|---|
| `firebase_core` | Inicialização do Firebase |
| `cloud_firestore` | Base de dados com sincronização em tempo real |
| `provider` | Gestão de estado |
| `http` | Pedidos à API da Open Library |
